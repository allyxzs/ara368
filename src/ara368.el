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
            (when (< c (1- l)) (push (cons i (1+ i)) arestas))
            (when (< r (1- l)) (push (cons i (+ i l)) arestas)))
          (setq c (1+ c))))
      (setq r (1+ r)))
    (setq arestas (nreverse arestas))
    (let* ((n (* l l)) (m (length arestas)) (total (expt 2 m))
           (conta 0) (mascara 0))
      (while (< mascara total)
        (let ((uf (ara368-uf-novo (+ n 2))) (c 0) (k 0) (lista arestas))
          (while (< c l)
            (ara368-uf-union uf c n)
            (ara368-uf-union uf (+ (* (1- l) l) c) (1+ n))
            (setq c (1+ c)))
          (while lista
            (when (/= 0 (logand mascara (expt 2 k)))
              (ara368-uf-union uf (caar lista) (cdar lista)))
            (setq lista (cdr lista) k (1+ k)))
          (when (= (ara368-uf-find uf n) (ara368-uf-find uf (1+ n)))
            (setq conta (1+ conta))))
        (setq mascara (1+ mascara)))
      (list conta total m))))

;;; ---------- constantes clássicas ----------

(defconst ara368-pc-sitio-quadrada 0.59274605079210
  "Limiar de sítios na rede quadrada (valor numérico da literatura).")
(defconst ara368-pc-ligacao-quadrada 0.5
  "Limiar de ligações na rede quadrada: exatamente 1/2 (Kesten, 1980).")
(defconst ara368-dim-fractal (/ 91.0 48.0)
  "Dimensão fractal do cluster percolante em 2D: 91/48.")

(defun ara368-pc-ligacao-favo ()
  "Limiar de ligações na rede favo de mel: 1 - 2*sin(pi/18)."
  (- 1.0 (* 2.0 (sin (/ float-pi 18.0)))))

;;; ---------- grade em texto ----------

(defun ara368-grade-texto (l p semente)
  "Grade ASCII: # cluster percolante, o ocupado, . vazio.
Devolve (TEXTO OCUPADOS PERCOLA MASSA-PERC NCLUSTERS MAIOR)."
  (ara368-lcg-semente semente)
  (let* ((g (ara368-sitio-grade l p)) (ocup (nth 0 g)) (uf (nth 1 g))
         (percola (nth 2 g)) (n (* l l))
         (raiz-topo (ara368-uf-find uf n))
         (stats (ara368-clusters l ocup uf))
         (ocupados 0) (massa 0) (linhas nil) (r 0))
    (while (< r l)
      (let ((linha "") (c 0))
        (while (< c l)
          (let ((i (+ (* r l) c)))
            (setq linha
                  (concat linha
                          (cond ((not (aref ocup i)) ".")
                                ((and percola
                                      (= (ara368-uf-find uf i) raiz-topo))
                                 (setq massa (1+ massa)) "#")
                                (t "o"))))
            (when (aref ocup i) (setq ocupados (1+ ocupados))))
          (setq c (1+ c)))
        (push linha linhas))
      (setq r (1+ r)))
    (list (mapconcat #'identity (nreverse linhas) "\n")
          ocupados percola massa (nth 0 stats) (nth 1 stats))))

;;; ---------- curva de travessia (gráfico) ----------

(defun ara368-curva ()
  "Pontos (P SITIO LIGACAO) da travessia, L=16, 200 tentativas.
Sementes fixas: sítio 368001, ligação 368002 (fluxo contínuo do LCG
ao longo da curva, como conferido em Python)."
  (let ((ps '(0.30 0.35 0.40 0.45 0.50 0.55 0.60 0.65 0.70 0.75 0.80))
        (sitio nil) (ligacao nil))
    (ara368-lcg-semente 368001)
    (dolist (p ps)
      (let ((conta 0) (k 0))
        (while (< k 200)
          (when (nth 2 (ara368-sitio-grade 16 p)) (setq conta (1+ conta)))
          (setq k (1+ k)))
        (push (/ conta 200.0) sitio)))
    (ara368-lcg-semente 368002)
    (dolist (p ps)
      (let ((conta 0) (k 0))
        (while (< k 200)
          (when (car (ara368-ligacao-uma 16 p)) (setq conta (1+ conta)))
          (setq k (1+ k)))
        (push (/ conta 200.0) ligacao)))
    (setq sitio (nreverse sitio) ligacao (nreverse ligacao))
    (let ((saida nil))
      (while ps
        (push (list (car ps) (car sitio) (car ligacao)) saida)
        (setq ps (cdr ps) sitio (cdr sitio) ligacao (cdr ligacao)))
      (nreverse saida))))

;;; ---------- gráfico SVG (identidade: buffer de editor) ----------

(defun ara368-grafico-svg ()
  "SVG da curva de travessia, gerado pelo núcleo, byte a byte estável."
  (let* ((curva (ara368-curva))
         (x0 90.0) (y0 60.0) (larg 560.0) (alt 340.0)
         (partes nil))
    (cl-flet ((px (p) (+ x0 (* (/ (- p 0.25) 0.60) larg)))
              (py (v) (+ y0 (* (- 1.0 v) alt))))
      (push "<?xml version=\"1.0\" encoding=\"UTF-8\"?>" partes)
      (push "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"760\" height=\"520\" viewBox=\"0 0 760 520\">" partes)
      (push "<rect width=\"760\" height=\"520\" fill=\"#161616\"/>" partes)
      (push "<text x=\"90\" y=\"34\" font-family=\"monospace\" font-size=\"17\" fill=\"#e8e3d3\">ARA 368 — probabilidade de travessia (L=16, 200 tentativas)</text>" partes)
      ;; grade de fundo e eixos
      (dolist (v '(0.0 0.25 0.5 0.75 1.0))
        (push (format "<line x1=\"%.1f\" y1=\"%.1f\" x2=\"%.1f\" y2=\"%.1f\" stroke=\"#333333\" stroke-width=\"1\"/>"
                      x0 (py v) (+ x0 larg) (py v)) partes)
        (push (format "<text x=\"52\" y=\"%.1f\" font-family=\"monospace\" font-size=\"13\" fill=\"#9a958a\">%s</text>"
                      (+ (py v) 4) (ara368-fmt v 2)) partes))
      (dolist (p '(0.3 0.4 0.5 0.6 0.7 0.8))
        (push (format "<text x=\"%.1f\" y=\"%.1f\" font-family=\"monospace\" font-size=\"13\" fill=\"#9a958a\" text-anchor=\"middle\">%s</text>"
                      (px p) (+ y0 alt 24) (ara368-fmt p 2)) partes))
      (push (format "<rect x=\"%.1f\" y=\"%.1f\" width=\"%.1f\" height=\"%.1f\" fill=\"none\" stroke=\"#6b675c\" stroke-width=\"1\"/>"
                    x0 y0 larg alt) partes)
      ;; limiares verticais
      (push (format "<line x1=\"%.1f\" y1=\"%.1f\" x2=\"%.1f\" y2=\"%.1f\" stroke=\"#c9a227\" stroke-width=\"1\" stroke-dasharray=\"5 4\"/>"
                    (px 0.5) y0 (px 0.5) (+ y0 alt)) partes)
      (push (format "<text x=\"%.1f\" y=\"%.1f\" font-family=\"monospace\" font-size=\"12\" fill=\"#c9a227\">p_c ligação = 1/2</text>"
                    (+ (px 0.5) 6) (+ y0 16)) partes)
      (push (format "<line x1=\"%.1f\" y1=\"%.1f\" x2=\"%.1f\" y2=\"%.1f\" stroke=\"#7fb069\" stroke-width=\"1\" stroke-dasharray=\"5 4\"/>"
                    (px ara368-pc-sitio-quadrada) y0
                    (px ara368-pc-sitio-quadrada) (+ y0 alt)) partes)
      (push (format "<text x=\"%.1f\" y=\"%.1f\" font-family=\"monospace\" font-size=\"12\" fill=\"#7fb069\">p_c sítio ≈ 0,5927</text>"
                    (+ (px ara368-pc-sitio-quadrada) 6) (+ y0 34)) partes)
      ;; curvas
      (dolist (serie '((1 "#7fb069" "sítios") (2 "#d98c4a" "ligações")))
        (let ((idx (nth 0 serie)) (cor (nth 1 serie)) (pontos ""))
          (dolist (pt curva)
            (setq pontos (concat pontos
                                 (format "%.1f,%.1f "
                                         (px (nth 0 pt)) (py (nth idx pt))))))
          (push (format "<polyline points=\"%s\" fill=\"none\" stroke=\"%s\" stroke-width=\"2\"/>"
                        pontos cor) partes)
          (dolist (pt curva)
            (push (format "<circle cx=\"%.1f\" cy=\"%.1f\" r=\"3\" fill=\"%s\"/>"
                          (px (nth 0 pt)) (py (nth idx pt)) cor) partes))))
      (push "<text x=\"90\" y=\"448\" font-family=\"monospace\" font-size=\"13\" fill=\"#7fb069\">— sítios</text>" partes)
      (push "<text x=\"190\" y=\"448\" font-family=\"monospace\" font-size=\"13\" fill=\"#d98c4a\">— ligações</text>" partes)
      (push "<text x=\"330\" y=\"448\" font-family=\"monospace\" font-size=\"13\" fill=\"#9a958a\">eixo x: p (probabilidade de ocupação/abertura)</text>" partes)
      ;; mode-line
      (push "<rect x=\"0\" y=\"486\" width=\"760\" height=\"34\" fill=\"#3a3a3a\"/>" partes)
      (push "<text x=\"14\" y=\"508\" font-family=\"monospace\" font-size=\"14\" fill=\"#e8e3d3\">-UUU:----F1  *ara368-grafico*   All   (Percolação)  L16  p_c sítio 0,5927  p_c ligação 1/2</text>" partes)
      (push "</svg>" partes)
      (concat (mapconcat #'identity (nreverse partes) "\n") "\n"))))

;;; ---------- página HTML (buffer de editor clássico) ----------

(defun ara368-pagina-html ()
  "Página gerada pelo núcleo: buffer escuro, fonte mono, mode-line."
  (concat
   "<!DOCTYPE html>\n<html lang=\"pt-BR\">\n<head>\n<meta charset=\"utf-8\">\n"
   "<title>*ara368* — Teoria da percolação</title>\n<style>\n"
   "body{background:#101010;color:#d8d3c3;font-family:\"DejaVu Sans Mono\",Menlo,Consolas,monospace;margin:0;padding:0 0 44px 0;font-size:15px;line-height:1.45}\n"
   ".barra-titulo{background:#2b2b2b;color:#e8e3d3;padding:6px 14px;border-bottom:1px solid #000}\n"
   ".buffer{max-width:880px;margin:0 auto;padding:18px 22px 30px 22px}\n"
   ".ln{color:#5f5a4e;user-select:none}\n"
   "h1{font-size:21px;font-weight:normal;color:#e8e3d3;margin:10px 0 2px 0}\n"
   ".slogan{color:#c9a227}\n"
   ".comentario{color:#8a9a7b}\n"
   ".palavra{color:#d98c4a}\n"
   "a{color:#7fb069}\n"
   "pre.grade{background:#161616;border:1px solid #333;padding:14px 16px;font-size:15px;line-height:1.25;overflow-x:auto;color:#d8d3c3}\n"
   ".cursor{display:inline-block;width:9px;height:17px;background:#e8e3d3;vertical-align:-3px}\n"
   ".minibuffer{background:#161616;border:1px solid #333;padding:12px 16px;margin:16px 0}\n"
   "label{color:#9a958a}\n"
   "input{background:#101010;color:#e8e3d3;border:1px solid #444;font-family:inherit;font-size:15px;padding:3px 7px;width:76px}\n"
   "button{background:#3a3a3a;color:#e8e3d3;border:1px solid #555;font-family:inherit;font-size:15px;padding:4px 14px;cursor:pointer}\n"
   "button:hover{background:#484848}\n"
   "table{border-collapse:collapse;margin:10px 0}\n"
   "td,th{border:1px solid #333;padding:5px 12px;text-align:left;font-weight:normal}\n"
   "th{color:#9a958a}\n"
   ".modeline{position:fixed;left:0;right:0;bottom:0;background:#3a3a3a;color:#e8e3d3;padding:7px 14px;border-top:1px solid #000;white-space:nowrap;overflow:hidden}\n"
   ".eco{color:#9a958a;min-height:22px}\n"
   "</style>\n</head>\n<body>\n"
   "<div class=\"barra-titulo\">Emacs — *ara368*</div>\n"
   "<div class=\"buffer\">\n"
   "<div><span class=\"ln\">  1 </span><span class=\"comentario\">;;; ara368.el --- teoria da percolação</span></div>\n"
   "<h1><span class=\"ln\">  2 </span>ARA 368 — Teoria da percolação</h1>\n"
   "<div><span class=\"ln\">  3 </span><span class=\"slogan\">\"Quando o caminho aparece\"</span> <span class=\"cursor\"></span></div>\n"
   "<p><span class=\"ln\">  4 </span>Uma grade de sítios ocupados ao acaso, cada um com "
   "probabilidade p. Abaixo de um limiar crítico p<sub>c</sub> só há ilhas; acima dele, "
   "um cluster gigante atravessa a grade de cima a baixo. Na rede quadrada, "
   "p<sub>c</sub> de ligações é exatamente 1/2 e o de sítios vale ≈ 0,592746.</p>\n"
   "<div class=\"minibuffer\">\n"
   "<div>M-x <span class=\"palavra\">percolacao-grade</span> RET</div>\n"
   "<p><label>L</label> <input id=\"l\" type=\"number\" value=\"24\" min=\"2\" max=\"60\"> "
   "<label>p</label> <input id=\"p\" type=\"text\" value=\"0.59\"> "
   "<label>semente</label> <input id=\"semente\" type=\"number\" value=\"371\"> "
   "<button id=\"rodar\">executar</button></p>\n"
   "<div class=\"eco\" id=\"eco\"># = cluster percolante · o = ocupado · . = vazio</div>\n"
   "</div>\n"
   "<pre class=\"grade\" id=\"grade\">(carregando a grade…)</pre>\n"
   "<div class=\"minibuffer\">\n"
   "<div>M-x <span class=\"palavra\">percolacao-travessia</span> RET</div>\n"
   "<p><label>tipo</label> <input id=\"tipo\" type=\"text\" value=\"sitio\" style=\"width:90px\"> "
   "<label>L</label> <input id=\"l2\" type=\"number\" value=\"16\" min=\"2\" max=\"48\"> "
   "<label>p</label> <input id=\"p2\" type=\"text\" value=\"0.592746\"> "
   "<label>tentativas</label> <input id=\"tent\" type=\"number\" value=\"200\" min=\"1\" max=\"2000\"> "
   "<button id=\"rodar2\">executar</button></p>\n"
   "<div class=\"eco\" id=\"eco2\">probabilidade de travessia topo–base por Monte Carlo (LCG de semente fixa)</div>\n"
   "</div>\n"
   "<h1><span class=\"ln\">  5 </span>Limiares críticos</h1>\n"
   "<table><tr><th>rede</th><th>tipo</th><th>p<sub>c</sub></th><th>nota</th></tr>\n"
   "<tr><td>quadrada</td><td>ligações</td><td>1/2 = 0,500000</td><td>exato (Kesten, 1980)</td></tr>\n"
   "<tr><td>quadrada</td><td>sítios</td><td>≈ 0,592746</td><td>numérico</td></tr>\n"
   "<tr><td>triangular</td><td>sítios</td><td>1/2 = 0,500000</td><td>exato</td></tr>\n"
   "<tr><td>favo de mel</td><td>ligações</td><td>1 − 2·sen(π/18) ≈ 0,652704</td><td>exato</td></tr>\n"
   "</table>\n"
   "<p><span class=\"comentario\">;; dimensão fractal do cluster percolante em 2D: 91/48 ≈ 1,895833</span></p>\n"
   "<p>API JSON: <a href=\"/api/resumo\">/api/resumo</a> · "
   "<a href=\"/api/grade?l=24&amp;p=0.59&amp;semente=371\">/api/grade</a> · "
   "<a href=\"/api/travessia?tipo=sitio&amp;l=16&amp;p=0.592746&amp;tentativas=200&amp;semente=368001\">/api/travessia</a></p>\n"
   "</div>\n"
   "<div class=\"modeline\">-UUU:----F1&nbsp;&nbsp;*ara368*&nbsp;&nbsp;&nbsp;All&nbsp;&nbsp;&nbsp;(Percolação)&nbsp;&nbsp;p<sub>c</sub> sítio 0,5927&nbsp;&nbsp;p<sub>c</sub> ligação 1/2&nbsp;&nbsp;--</div>\n"
   "<script>\n"
   "function mostrarGrade(){\n"
   "  var l=document.getElementById('l').value, p=document.getElementById('p').value, s=document.getElementById('semente').value;\n"
   "  fetch('/api/grade?l='+l+'&p='+p+'&semente='+s).then(function(r){return r.json();}).then(function(d){\n"
   "    if(d.erro){document.getElementById('eco').textContent='erro: '+d.erro;return;}\n"
   "    document.getElementById('grade').textContent=d.grade.join('\\n');\n"
   "    document.getElementById('eco').textContent='ocupados '+d.ocupados+'/'+(d.l*d.l)+' · clusters '+d.clusters+' · maior '+d.maior_cluster+' · '+(d.percola?('PERCOLA — cluster percolante com '+d.massa_percolante+' sítios'):'não percola');\n"
   "  });\n"
   "}\n"
   "function mostrarTravessia(){\n"
   "  var t=document.getElementById('tipo').value, l=document.getElementById('l2').value, p=document.getElementById('p2').value, n=document.getElementById('tent').value;\n"
   "  document.getElementById('eco2').textContent='calculando…';\n"
   "  fetch('/api/travessia?tipo='+t+'&l='+l+'&p='+p+'&tentativas='+n+'&semente=368001').then(function(r){return r.json();}).then(function(d){\n"
   "    if(d.erro){document.getElementById('eco2').textContent='erro: '+d.erro;return;}\n"
   "    document.getElementById('eco2').textContent=d.tipo+' L='+d.l+' p='+d.p+': travessia '+d.travessias+'/'+d.tentativas+' = '+d.probabilidade;\n"
   "  });\n"
   "}\n"
   "document.getElementById('rodar').addEventListener('click',mostrarGrade);\n"
   "document.getElementById('rodar2').addEventListener('click',mostrarTravessia);\n"
   "mostrarGrade();\n"
   "</script>\n</body>\n</html>\n"))

;;; ---------- comandos de texto ----------

(defun ara368--linha () (princ (concat (make-string 64 ?-) "\n")))

(defun ara368-cmd-pc ()
  (princ "Limiares críticos de percolação (p_c)\n")
  (ara368--linha)
  (princ "rede quadrada, ligações : 1/2 = 0,500000  (exato, Kesten 1980)\n")
  (princ (format "rede quadrada, sítios   : %s  (numérico)\n"
                 (ara368-fmt ara368-pc-sitio-quadrada 6)))
  (princ "rede triangular, sítios : 1/2 = 0,500000  (exato)\n")
  (princ (format "rede favo de mel, lig.  : 1 - 2*sen(pi/18) = %s  (exato)\n"
                 (ara368-fmt (ara368-pc-ligacao-favo) 6)))
  (princ (format "dimensão fractal (2D)   : 91/48 = %s\n"
                 (ara368-fmt ara368-dim-fractal 6)))
  (princ "expoentes 2D: nu = 4/3, beta = 5/36, gama = 43/18, tau = 187/91\n"))

(defun ara368-cmd-exato (l)
  (let ((s (ara368-exato-sitio l)))
    (princ (format "sítios   L=%d, p=1/2: %d/%d configurações percolam = %s\n"
                   l (car s) (cdr s)
                   (ara368-fmt (/ (float (car s)) (cdr s)) 6))))
  (let ((b (ara368-exato-ligacao l)))
    (princ (format "ligações L=%d, p=1/2: %d/%d configurações percolam = %s (%d arestas)\n"
                   l (nth 0 b) (nth 1 b)
                   (ara368-fmt (/ (float (nth 0 b)) (nth 1 b)) 6)
                   (nth 2 b)))))

(defun ara368-cmd-grade (l p semente)
  (let ((g (ara368-grade-texto l p semente)))
    (princ (format "grade de sítios L=%d, p=%s, semente %d\n"
                   l (ara368-fmt p 4) semente))
    (princ (concat (nth 0 g) "\n"))
    (princ (format "ocupados %d/%d · clusters %d · maior cluster %d · %s\n"
                   (nth 1 g) (* l l) (nth 4 g) (nth 5 g)
                   (if (nth 2 g)
                       (format "PERCOLA (cluster percolante: %d sítios)"
                               (nth 3 g))
                     "não percola")))))

(defun ara368-cmd-travessia (tipo l p tentativas semente)
  (let ((conta (if (equal tipo "ligacao")
                   (ara368-ligacao-travessia l p tentativas semente)
                 (ara368-sitio-travessia l p tentativas semente))))
    (princ (format "%s L=%d, p=%s: travessia %d/%d = %s (semente %d)\n"
                   (if (equal tipo "ligacao") "ligações" "sítios")
                   l (ara368-fmt p 6) conta tentativas
                   (ara368-fmt (/ (float conta) tentativas) 3) semente))))

(defun ara368-cmd-escala ()
  (princ "Massa média do maior cluster de sítios em p_c ≈ 0,592746\n")
  (princ "(100 grades por L, semente 368003; teoria: massa ~ L^(91/48))\n")
  (ara368-lcg-semente 368003)
  (dolist (l '(8 16 32 64))
    (let ((soma 0) (k 0))
      (while (< k 100)
        (let ((g (ara368-sitio-grade l ara368-pc-sitio-quadrada)))
          (setq soma (+ soma (nth 1 (ara368-clusters
                                     l (nth 0 g) (nth 1 g))))))
        (setq k (1+ k)))
      (let ((media (/ soma 100.0)) (teoria (expt (float l) ara368-dim-fractal)))
        (princ (format "L=%-3d massa média %9s   L^(91/48) = %9s   razão %s\n"
                       l (ara368-fmt media 2) (ara368-fmt teoria 2)
                       (ara368-fmt (/ media teoria) 4)))))))

(defun ara368-cmd-demo ()
  (princ "ARA 368 — Teoria da percolação\n")
  (princ "\"Quando o caminho aparece\"\n")
  (ara368--linha)
  (ara368-cmd-pc)
  (ara368--linha)
  (princ "Enumeração exata em p = 1/2 (todas as configurações):\n")
  (ara368-cmd-exato 2)
  (ara368-cmd-exato 3)
  (ara368--linha)
  (ara368-cmd-grade 20 0.59 371)
  (princ "(# cluster percolante, o ocupado, . vazio)\n")
  (ara368--linha)
  (princ "Probabilidade de travessia, L=16, 200 tentativas:\n")
  (dolist (p '(0.50 0.55 0.59 0.592746 0.65))
    (ara368-cmd-travessia "sitio" 16 p 200 368001))
  (princ "ligações (p_c = 1/2 exato):\n")
  (dolist (p '(0.45 0.50 0.55))
    (ara368-cmd-travessia "ligacao" 16 p 200 368002))
  (ara368--linha)
  (ara368-cmd-escala))

;;; ---------- API JSON (para o despachante web) ----------

(defun ara368--json-erro (msg)
  (princ (format "{\"erro\": \"%s\"}\n" msg))
  (kill-emacs 2))

(defun ara368--param (params nome padrao)
  (let ((par (assoc nome params))) (if par (cdr par) padrao)))

(defun ara368--param-num (params nome padrao min max)
  (let* ((txt (ara368--param params nome nil))
         (valor (if txt (string-to-number txt) padrao)))
    (when (and txt (not (string-match-p "\\`[0-9]+\\(\\.[0-9]+\\)?\\'" txt)))
      (ara368--json-erro (format "parâmetro %s inválido" nome)))
    (when (or (< valor min) (> valor max))
      (ara368--json-erro
       (format "parâmetro %s fora do intervalo [%s, %s]" nome min max)))
    valor))

(defun ara368-cmd-api (rota params)
  (cond
   ((equal rota "/api/resumo")
    (princ (format (concat "{\"projeto\": \"ARA 368\", \"tema\": \"teoria da percolação\", "
                           "\"slogan\": \"Quando o caminho aparece\", \"versao\": \"%s\", "
                           "\"pc_ligacao_quadrada\": 0.5, \"pc_sitio_quadrada\": %s, "
                           "\"pc_ligacao_favo\": %s, \"dimensao_fractal\": %s}\n")
                   ara368-versao
                   (ara368-fmt-ponto ara368-pc-sitio-quadrada 6)
                   (ara368-fmt-ponto (ara368-pc-ligacao-favo) 6)
                   (ara368-fmt-ponto ara368-dim-fractal 6))))
   ((equal rota "/api/grade")
    (let* ((l (floor (ara368--param-num params "l" 24 2 60)))
           (p (ara368--param-num params "p" 0.59 0 1))
           (semente (floor (ara368--param-num params "semente" 371 0 2147483647)))
           (g (ara368-grade-texto l p semente))
           (linhas (split-string (nth 0 g) "\n")))
      (princ (format (concat "{\"l\": %d, \"p\": %s, \"semente\": %d, "
                             "\"ocupados\": %d, \"clusters\": %d, "
                             "\"maior_cluster\": %d, \"percola\": %s, "
                             "\"massa_percolante\": %d, \"grade\": [%s]}\n")
                     l (ara368-fmt-ponto p 6) semente (nth 1 g) (nth 4 g)
                     (nth 5 g) (if (nth 2 g) "true" "false") (nth 3 g)
                     (mapconcat (lambda (s) (format "\"%s\"" s))
                                linhas ", ")))))
   ((equal rota "/api/travessia")
    (let* ((tipo (ara368--param params "tipo" "sitio"))
           (l (floor (ara368--param-num params "l" 16 2 48)))
           (p (ara368--param-num params "p" 0.592746 0 1))
           (tent (floor (ara368--param-num params "tentativas" 200 1 2000)))
           (semente (floor (ara368--param-num params "semente" 368001 0 2147483647))))
      (unless (member tipo '("sitio" "ligacao"))
        (ara368--json-erro "tipo deve ser sitio ou ligacao"))
      (let ((conta (if (equal tipo "ligacao")
                       (ara368-ligacao-travessia l p tent semente)
                     (ara368-sitio-travessia l p tent semente))))
        (princ (format (concat "{\"tipo\": \"%s\", \"l\": %d, \"p\": %s, "
                               "\"tentativas\": %d, \"semente\": %d, "
                               "\"travessias\": %d, \"probabilidade\": %s}\n")
                       tipo l (ara368-fmt-ponto p 6) tent semente conta
                       (ara368-fmt-ponto (/ (float conta) tent) 3))))))
   (t (ara368--json-erro "rota desconhecida"))))

;;; ---------- testes internos ----------

(defvar ara368--testes-total 0)
(defvar ara368--testes-falhas 0)

(defun ara368--checa (nome condicao)
  (setq ara368--testes-total (1+ ara368--testes-total))
  (unless condicao
    (setq ara368--testes-falhas (1+ ara368--testes-falhas))
    (princ (format "FALHOU: %s\n" nome))))

(defun ara368--perto (a b tol) (< (abs (- a b)) tol))

(defun ara368-cmd-test ()
  (setq ara368--testes-total 0 ara368--testes-falhas 0)
  ;; LCG: primeiros uniformes da semente 1 (conferidos em Python)
  (ara368-lcg-semente 1)
  (ara368--checa "lcg u1" (ara368--perto (ara368-lcg-uniforme) 0.513870 1e-6))
  (ara368--checa "lcg u2" (ara368--perto (ara368-lcg-uniforme) 0.175741 1e-6))
  (ara368--checa "lcg u3" (ara368--perto (ara368-lcg-uniforme) 0.308652 1e-6))
  (ara368-lcg-semente 42)
  (let ((ok t) (k 0))
    (while (< k 1000)
      (let ((u (ara368-lcg-uniforme)))
        (when (or (< u 0.0) (>= u 1.0)) (setq ok nil)))
      (setq k (1+ k)))
    (ara368--checa "lcg em [0,1)" ok))
  ;; union-find básico
  (let ((uf (ara368-uf-novo 5)))
    (ara368-uf-union uf 0 1) (ara368-uf-union uf 1 2)
    (ara368--checa "uf transitivo" (= (ara368-uf-find uf 0)
                                       (ara368-uf-find uf 2)))
    (ara368--checa "uf separado" (/= (ara368-uf-find uf 0)
                                      (ara368-uf-find uf 3)))
    (ara368-uf-union uf 3 4) (ara368-uf-union uf 2 3)
    (ara368--checa "uf tudo junto" (= (ara368-uf-find uf 0)
                                       (ara368-uf-find uf 4))))
  ;; enumeração exata em p=1/2 (conferida em Python)
  (ara368--checa "exato sitio L=1" (equal (ara368-exato-sitio 1) '(1 . 2)))
  (ara368--checa "exato sitio L=2" (equal (ara368-exato-sitio 2) '(7 . 16)))
  (ara368--checa "exato sitio L=3" (equal (ara368-exato-sitio 3) '(197 . 512)))
  (ara368--checa "exato ligacao L=2" (equal (ara368-exato-ligacao 2) '(12 16 4)))
  (ara368--checa "exato ligacao L=3" (equal (ara368-exato-ligacao 3) '(2752 4096 12)))
  (ara368--checa "exato sitio L=2 prob"
                 (ara368--perto (/ 7.0 16) 0.4375 1e-12))
  ;; extremos p=0 e p=1
  (ara368--checa "sitio p=0 nunca" (= 0 (ara368-sitio-travessia 10 0.0 50 7)))
  (ara368--checa "sitio p=1 sempre" (= 50 (ara368-sitio-travessia 10 1.0 50 7)))
  (ara368--checa "ligacao p=0 nunca" (= 0 (ara368-ligacao-travessia 10 0.0 50 7)))
  (ara368--checa "ligacao p=1 sempre" (= 50 (ara368-ligacao-travessia 10 1.0 50 7)))
  ;; grade da demo (semente 371, conferida em Python)
  (let ((g (ara368-grade-texto 20 0.59 371)))
    (ara368--checa "grade ocupados 235" (= 235 (nth 1 g)))
    (ara368--checa "grade percola" (nth 2 g))
    (ara368--checa "grade massa percolante 193" (= 193 (nth 3 g)))
    (ara368--checa "grade clusters 12" (= 12 (nth 4 g)))
    (ara368--checa "grade maior 193" (= 193 (nth 5 g)))
    (ara368--checa "grade 20 linhas"
                   (= 20 (length (split-string (nth 0 g) "\n")))))
  (let ((g (ara368-grade-texto 24 0.59 371)))
    (ara368--checa "grade24 ocupados 338" (= 338 (nth 1 g)))
    (ara368--checa "grade24 clusters 15" (= 15 (nth 4 g)))
    (ara368--checa "grade24 maior 317" (= 317 (nth 5 g))))
  ;; determinismo: mesma semente, mesma grade
  (ara368--checa "grade determinística"
                 (equal (nth 0 (ara368-grade-texto 12 0.59 5))
                        (nth 0 (ara368-grade-texto 12 0.59 5))))
  ;; travessia Monte Carlo, L=16, 200 tentativas, sementes fixas
  (ara368--checa "trav sitio p=0,50" (= 11 (ara368-sitio-travessia 16 0.50 200 368001)))
  (ara368--checa "trav sitio p=0,55" (= 48 (ara368-sitio-travessia 16 0.55 200 368001)))
  (ara368--checa "trav sitio p=0,59" (= 105 (ara368-sitio-travessia 16 0.59 200 368001)))
  (ara368--checa "trav sitio p=pc" (= 109 (ara368-sitio-travessia 16 0.592746 200 368001)))
  (ara368--checa "trav sitio p=0,65" (= 167 (ara368-sitio-travessia 16 0.65 200 368001)))
  (ara368--checa "trav ligacao p=0,45" (= 39 (ara368-ligacao-travessia 16 0.45 200 368002)))
  (ara368--checa "trav ligacao p=0,50" (= 110 (ara368-ligacao-travessia 16 0.50 200 368002)))
  (ara368--checa "trav ligacao p=0,55" (= 175 (ara368-ligacao-travessia 16 0.55 200 368002)))
  ;; monotonicidade grosseira da curva de sítios
  (ara368--checa "travessia cresce com p"
                 (< (ara368-sitio-travessia 16 0.50 200 368001)
                    (ara368-sitio-travessia 16 0.65 200 368001)))
  ;; curva do gráfico (fluxo contínuo, conferida em Python)
  (let ((curva (ara368-curva)))
    (ara368--checa "curva 11 pontos" (= 11 (length curva)))
    (ara368--checa "curva sitio p=0,30 zero"
                   (= 0.0 (nth 1 (nth 0 curva))))
    (ara368--checa "curva sitio p=0,50"
                   (ara368--perto (nth 1 (nth 4 curva)) 0.060 1e-9))
    (ara368--checa "curva sitio p=0,60"
                   (ara368--perto (nth 1 (nth 6 curva)) 0.625 1e-9))
    (ara368--checa "curva sitio p=0,80 um"
                   (= 1.0 (nth 1 (nth 10 curva))))
    (ara368--checa "curva ligacao p=0,50"
                   (ara368--perto (nth 2 (nth 4 curva)) 0.595 1e-9))
    (ara368--checa "curva ligacao p=0,65 um"
                   (= 1.0 (nth 2 (nth 7 curva))))
    (let ((ok t) (ant -1.0))
      (dolist (pt curva)
        (when (< (nth 1 pt) ant) (setq ok nil))
        (setq ant (nth 1 pt)))
      (ara368--checa "curva sitio monótona" ok)))
  ;; massa do maior cluster e escala
  (ara368--checa "massa media L=16 semente 999"
                 (ara368--perto (ara368-massa-media-maior
                                 16 ara368-pc-sitio-quadrada 100 999)
                                104.55 0.01))
  (ara368--checa "dimensao fractal 91/48"
                 (ara368--perto ara368-dim-fractal 1.895833 1e-6))
  (ara368--checa "16^(91/48)"
                 (ara368--perto (expt 16.0 ara368-dim-fractal) 191.78 0.05))
  ;; constantes clássicas
  (ara368--checa "pc ligacao quadrada 1/2"
                 (= 0.5 ara368-pc-ligacao-quadrada))
  (ara368--checa "pc sitio quadrada"
                 (ara368--perto ara368-pc-sitio-quadrada 0.592746 1e-6))
  (ara368--checa "pc ligacao favo"
                 (ara368--perto (ara368-pc-ligacao-favo) 0.652704 1e-6))
  (ara368--checa "beta 5/36" (ara368--perto (/ 5.0 36) 0.138889 1e-6))
  (ara368--checa "gama 43/18" (ara368--perto (/ 43.0 18) 2.388889 1e-6))
  (ara368--checa "nu 4/3" (ara368--perto (/ 4.0 3) 1.333333 1e-6))
  (ara368--checa "tau 187/91" (ara368--perto (/ 187.0 91) 2.054945 1e-6))
  ;; formatação pt-BR
  (ara368--checa "fmt virgula" (equal (ara368-fmt 0.592746 6) "0,592746"))
  (ara368--checa "fmt inteiro" (equal (ara368-fmt 2.0 2) "2,00"))
  (ara368--checa "fmt ponto json"
                 (equal (ara368-fmt-ponto 0.5 3) "0.500"))
  ;; clusters: soma dos tamanhos = ocupados
  (ara368-lcg-semente 123)
  (let* ((g (ara368-sitio-grade 14 0.6))
         (stats (ara368-clusters 14 (nth 0 g) (nth 1 g)))
         (soma 0) (ocupados 0) (i 0))
    (dolist (s (nth 2 stats)) (setq soma (+ soma s)))
    (while (< i 196)
      (when (aref (nth 0 g) i) (setq ocupados (1+ ocupados)))
      (setq i (1+ i)))
    (ara368--checa "soma clusters = ocupados" (= soma ocupados))
    (ara368--checa "maior <= ocupados" (<= (nth 1 stats) ocupados)))
  ;; p=1: um único cluster com todos os sítios
  (ara368-lcg-semente 9)
  (let* ((g (ara368-sitio-grade 8 1.0))
         (stats (ara368-clusters 8 (nth 0 g) (nth 1 g))))
    (ara368--checa "p=1 um cluster" (= 1 (nth 0 stats)))
    (ara368--checa "p=1 maior 64" (= 64 (nth 1 stats)))
    (ara368--checa "p=1 percola" (nth 2 g)))
  ;; p=0: nenhum cluster
  (ara368-lcg-semente 9)
  (let* ((g (ara368-sitio-grade 8 0.0))
         (stats (ara368-clusters 8 (nth 0 g) (nth 1 g))))
    (ara368--checa "p=0 zero clusters" (= 0 (nth 0 stats)))
    (ara368--checa "p=0 nao percola" (not (nth 2 g))))
  ;; ligações: contagem de arestas L=16 -> 2*16*15 = 480
  (ara368-lcg-semente 3)
  (let ((r (ara368-ligacao-uma 16 1.0)))
    (ara368--checa "ligacao total arestas 480" (= 480 (nth 2 r)))
    (ara368--checa "ligacao p=1 todas abertas" (= 480 (nth 1 r))))
  ;; página e gráfico contêm a identidade
  (ara368--checa "pagina tem modeline"
                 (string-match-p "modeline" (ara368-pagina-html)))
  (ara368--checa "pagina tem slogan"
                 (string-match-p "Quando o caminho aparece"
                                 (ara368-pagina-html)))
  (let ((svg (ara368-grafico-svg)))
    (ara368--checa "svg comeca com xml"
                   (string-prefix-p "<?xml" svg))
    (ara368--checa "svg termina com newline"
                   (string-suffix-p "</svg>\n" svg))
    (ara368--checa "svg tem pc ligacao"
                   (string-match-p "p_c ligação = 1/2" svg)))
  (princ (format "testes internos: %d/%d passaram\n"
                 (- ara368--testes-total ara368--testes-falhas)
                 ara368--testes-total))
  (when (> ara368--testes-falhas 0) (kill-emacs 1)))

;;; ---------- entrada ----------

(defun ara368-ajuda ()
  (princ "ARA 368 — Teoria da percolação (\"Quando o caminho aparece\")\n")
  (princ "Uso: ./bin/ara368 <comando> [argumentos]\n\n")
  (princ "  demo                          demonstração completa determinística\n")
  (princ "  grade [L] [p] [semente]       grade de sítios em texto (20 0.59 371)\n")
  (princ "  sitio [L] [p] [tent] [sem]    travessia de sítios (16 0.592746 200 368001)\n")
  (princ "  ligacao [L] [p] [tent] [sem]  travessia de ligações (16 0.5 200 368002)\n")
  (princ "  exato [L]                     enumeração exata em p=1/2 (2 ou 3)\n")
  (princ "  pc                            limiares críticos clássicos\n")
  (princ "  escala                        massa do maior cluster ~ L^(91/48)\n")
  (princ "  curva                         curva de travessia (dados do gráfico)\n")
  (princ "  grafico                       SVG da curva (stdout)\n")
  (princ "  pagina                        HTML da interface web (stdout)\n")
  (princ "  serve [--port 3680]           interface web em 127.0.0.1:3680\n")
  (princ "  test                          testes internos\n")
  (princ "  --version                     versão\n"))

(defun ara368--num (args idx padrao)
  (if (nth idx args) (string-to-number (nth idx args)) padrao))

(defun ara368-main ()
  (let* ((args (if (equal (car command-line-args-left) "--")
                   (cdr command-line-args-left)
                 command-line-args-left))
         (cmd (car args)) (resto (cdr args)))
    (cond
     ((member cmd '("--version" "versao" "-V"))
      (princ (format "ARA 368 %s\n" ara368-versao)))
     ((equal cmd "demo") (ara368-cmd-demo))
     ((equal cmd "pc") (ara368-cmd-pc))
     ((equal cmd "escala") (ara368-cmd-escala))
     ((equal cmd "grade")
      (ara368-cmd-grade (floor (ara368--num resto 0 20))
                        (ara368--num resto 1 0.59)
                        (floor (ara368--num resto 2 371))))
     ((equal cmd "sitio")
      (ara368-cmd-travessia "sitio" (floor (ara368--num resto 0 16))
                            (ara368--num resto 1 0.592746)
                            (floor (ara368--num resto 2 200))
                            (floor (ara368--num resto 3 368001))))
     ((equal cmd "ligacao")
      (ara368-cmd-travessia "ligacao" (floor (ara368--num resto 0 16))
                            (ara368--num resto 1 0.5)
                            (floor (ara368--num resto 2 200))
                            (floor (ara368--num resto 3 368002))))
     ((equal cmd "exato")
      (ara368-cmd-exato (floor (ara368--num resto 0 3))))
     ((equal cmd "curva")
      (princ "p;sitio;ligacao (L=16, 200 tentativas)\n")
      (dolist (pt (ara368-curva))
        (princ (format "%s;%s;%s\n" (ara368-fmt (nth 0 pt) 2)
                       (ara368-fmt (nth 1 pt) 3)
                       (ara368-fmt (nth 2 pt) 3)))))
     ((equal cmd "grafico") (princ (ara368-grafico-svg)))
     ((equal cmd "pagina") (princ (ara368-pagina-html)))
     ((equal cmd "test") (ara368-cmd-test))
     ((equal cmd "api")
      (let ((params nil))
        (dolist (par (cdr resto))
          (when (string-match "\\`\\([^=]+\\)=\\(.*\\)\\'" par)
            (push (cons (match-string 1 par) (match-string 2 par)) params)))
        (ara368-cmd-api (car resto) params)))
     ((member cmd '("ajuda" "--help" "-h" nil)) (ara368-ajuda))
     (t (princ (format "Comando desconhecido: %s\n\n" cmd))
        (ara368-ajuda)
        (kill-emacs 1)))))

(ara368-main)

;;; ara368.el ends here
