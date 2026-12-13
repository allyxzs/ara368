;;; ara368.el --- ARA 368: teoria da percolação -*- lexical-binding: t; coding: utf-8 -*-

;; Linguagem principal: Emacs Lisp.
;; ARA 368 — Teoria da percolação, slogan "Quando o caminho aparece".
;; Núcleo 100% Emacs Lisp em modo batch: percolação de sítios e de
;; ligações na rede quadrada, union-find com nós virtuais de topo e
;; base, enumeração exata em redes pequenas, Monte Carlo com LCG de
;; semente fixa (determinístico), escala da massa do maior cluster e
;; os limiares críticos clássicos.  O Emacs não tem servidor HTTP
;; utilizável em batch sem pacotes externos, então `serve' usa o
;; despachante mínimo em src/web.py, que só entrega respostas
;; calculadas aqui (página HTML e JSON saem deste arquivo).

;;; Code:

(require 'cl-lib)

(defconst ara368-versao "1.0.0")

;;; ---------- utilidades de formatação (pt-BR) ----------

(defun ara368--virgula (s)
  "Troca o ponto decimal de S por vírgula."
  (replace-regexp-in-string "\\." "," s))

(defun ara368-fmt (x casas)
  "Formata X com CASAS decimais e vírgula decimal."
  (ara368--virgula (format (format "%%.%df" casas) x)))

(defun ara368-fmt-ponto (x casas)
  "Formata X com CASAS decimais e ponto (JSON/SVG)."
  (format (format "%%.%df" casas) x))

;;; ---------- LCG determinístico ----------
;; x <- (1103515245*x + 12345) mod 2^31 ; uniforme = x / 2^31.
;; Mesma recorrência conferida em Python antes de fixar as âncoras.

(defvar ara368--lcg-estado 1)

(defun ara368-lcg-semente (semente)
  (setq ara368--lcg-estado (mod semente 2147483648)))

(defun ara368-lcg-uniforme ()
  ;; 1103515245 = 33676*2^15 + 20077; produto em pedaços de 15 bits
  ;; para ficar nos fixnums (sem bignum), mesma sequência exata.
  (let* ((x ara368--lcg-estado)
         (x1 (ash x -15)) (x0 (logand x 32767)))
    (setq ara368--lcg-estado
          (logand (+ (* 20077 x0)
                     (ash (logand (+ (* 20077 x1) (* 33676 x0)) 65535) 15)
                     (ash (logand (* 33676 x1) 1) 30)
                     12345)
                  2147483647)))
  (/ (float ara368--lcg-estado) 2147483648.0))

;;; ---------- union-find ----------
;; Vetores pai[] e tam[]; find iterativo com compressão de caminho
;; (path halving), union por tamanho.

(defun ara368-uf-novo (n)
  (let ((pai (make-vector n 0)) (tam (make-vector n 1)) (i 0))
    (while (< i n) (aset pai i i) (setq i (1+ i)))
    (cons pai tam)))

(defun ara368-uf-find (uf a)
  (let ((pai (car uf)))
    (while (/= (aref pai a) a)
      (aset pai a (aref pai (aref pai a)))
      (setq a (aref pai a)))
    a))

(defun ara368-uf-union (uf a b)
  (let ((ra (ara368-uf-find uf a)) (rb (ara368-uf-find uf b))
        (pai (car uf)) (tam (cdr uf)))
    (unless (= ra rb)
      (when (< (aref tam ra) (aref tam rb))
        (let ((tmp ra)) (setq ra rb rb tmp)))
      (aset pai rb ra)
      (aset tam ra (+ (aref tam ra) (aref tam rb))))))

;;; ---------- percolação de sítios ----------
;; Grade L x L; sítio ocupado com probabilidade p (sorteio em ordem
;; de leitura: linha a linha).  Nós virtuais: topo = L*L, base =
;; L*L+1.  Percola quando topo e base estão no mesmo conjunto.
;; Devolve (OCUPADOS UF PERCOLA) com OCUPADOS vetor de t/nil.

(defun ara368-sitio-grade (l p)
  (let* ((n (* l l)) (ocup (make-vector n nil))
         (uf (ara368-uf-novo (+ n 2))) (topo n) (base (1+ n))
         (r 0))
    (while (< r l)
      (let ((c 0))
        (while (< c l)
          (let ((i (+ (* r l) c)))
            (when (< (ara368-lcg-uniforme) p)
              (aset ocup i t)
              (when (= r 0) (ara368-uf-union uf i topo))
              (when (= r (1- l)) (ara368-uf-union uf i base))
              ;; vizinhos já sorteados: esquerda e acima (cada par
              ;; adjacente entra uma única vez)
              (when (and (> c 0) (aref ocup (1- i)))
                (ara368-uf-union uf i (1- i)))
              (when (and (> r 0) (aref ocup (- i l)))
                (ara368-uf-union uf i (- i l)))))
          (setq c (1+ c))))
      (setq r (1+ r)))
    (list ocup uf (= (ara368-uf-find uf topo) (ara368-uf-find uf base)))))

(defun ara368-sitio-travessia (l p tentativas semente)
  "Conta travessias topo-base em TENTATIVAS grades L x L de sítios."
  (ara368-lcg-semente semente)
  (let ((conta 0) (k 0))
    (while (< k tentativas)
      (when (nth 2 (ara368-sitio-grade l p)) (setq conta (1+ conta)))
      (setq k (1+ k)))
    conta))

;;; ---------- percolação de ligações ----------
;; Sítios sempre presentes; cada aresta (direita, depois baixo, em
;; ordem de leitura) abre com probabilidade p.

(defun ara368-ligacao-uma (l p)
  "Uma grade de ligações; devolve (PERCOLA ABERTAS TOTAL)."
  (let* ((n (* l l)) (uf (ara368-uf-novo (+ n 2)))
         (topo n) (base (1+ n)) (abertas 0) (total 0) (c 0) (r 0))
    (while (< c l)
      (ara368-uf-union uf c topo)
      (ara368-uf-union uf (+ (* (1- l) l) c) base)
      (setq c (1+ c)))
    (while (< r l)
      (setq c 0)
      (while (< c l)
        (let ((i (+ (* r l) c)))
          (when (< c (1- l))
            (setq total (1+ total))
            (when (< (ara368-lcg-uniforme) p)
              (ara368-uf-union uf i (1+ i)) (setq abertas (1+ abertas))))
          (when (< r (1- l))
            (setq total (1+ total))
            (when (< (ara368-lcg-uniforme) p)
              (ara368-uf-union uf i (+ i l)) (setq abertas (1+ abertas)))))
        (setq c (1+ c)))
      (setq r (1+ r)))
    (list (= (ara368-uf-find uf topo) (ara368-uf-find uf base))
          abertas total)))

(defun ara368-ligacao-travessia (l p tentativas semente)
  (ara368-lcg-semente semente)
  (let ((conta 0) (k 0))
    (while (< k tentativas)
      (when (car (ara368-ligacao-uma l p)) (setq conta (1+ conta)))
      (setq k (1+ k)))
    conta))

;;; ---------- estatísticas de clusters (sítios) ----------

(defun ara368-clusters (l ocup uf)
  "Devolve (NCLUSTERS MAIOR TAMANHOS-DESC) dos sítios ocupados."
  (let ((conta (make-hash-table :test 'eq)) (i 0) (n (* l l)))
    (while (< i n)
      (when (aref ocup i)
        (let ((raiz (ara368-uf-find uf i)))
          (puthash raiz (1+ (gethash raiz conta 0)) conta)))
      (setq i (1+ i)))
    (let ((tamanhos nil))
      (maphash (lambda (_k v) (push v tamanhos)) conta)
      (setq tamanhos (sort tamanhos #'>))
      (list (length tamanhos) (or (car tamanhos) 0) tamanhos))))

(defun ara368-massa-media-maior (l p tentativas semente)
  "Massa média do maior cluster de sítios em TENTATIVAS grades."
  (ara368-lcg-semente semente)
  (let ((soma 0) (k 0))
    (while (< k tentativas)
      (let ((g (ara368-sitio-grade l p)))
        (setq soma (+ soma (nth 1 (ara368-clusters l (nth 0 g) (nth 1 g))))))
      (setq k (1+ k)))
    (/ (float soma) tentativas)))

;;; ---------- enumeração exata em p = 1/2 ----------

(defun ara368-exato-sitio (l)
  "Conta configurações de sítios L x L que percolam (todas as 2^(L*L))."
  (let* ((n (* l l)) (total (expt 2 n)) (conta 0) (mascara 0))
    (while (< mascara total)
      (let ((ocup (make-vector n nil)) (uf (ara368-uf-novo (+ n 2)))
            (i 0) (r 0))
        (while (< i n)
          (when (/= 0 (logand mascara (expt 2 i))) (aset ocup i t))
          (setq i (1+ i)))
        (while (< r l)
          (let ((c 0))
            (while (< c l)
              (let ((j (+ (* r l) c)))
                (when (aref ocup j)
                  (when (= r 0) (ara368-uf-union uf j n))
                  (when (= r (1- l)) (ara368-uf-union uf j (1+ n)))
                  (when (and (< c (1- l)) (aref ocup (1+ j)))
                    (ara368-uf-union uf j (1+ j)))
                  (when (and (< r (1- l)) (aref ocup (+ j l)))
                    (ara368-uf-union uf j (+ j l)))))
              (setq c (1+ c))))
          (setq r (1+ r)))
        (when (= (ara368-uf-find uf n) (ara368-uf-find uf (1+ n)))
          (setq conta (1+ conta))))
      (setq mascara (1+ mascara)))
    (cons conta total)))

(defun ara368-exato-ligacao (l)
  "Conta configurações de ligações L x L que percolam em p = 1/2."
  (let ((arestas nil) (r 0))
    (while (< r l)
      (let ((c 0))
        (while (< c l)
          (let ((i (+ (* r l) c)))
