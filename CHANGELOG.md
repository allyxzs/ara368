# Changelog

## 1.0.0 — 2026-12-13

- Lançamento inicial do ARA 368: teoria da percolação em Emacs Lisp
  (modo batch, sem pacotes externos), slogan "Quando o caminho
  aparece".
- Núcleo 100% Emacs Lisp: percolação de sítios e de ligações na
  rede quadrada com union-find e nós virtuais de topo/base,
  enumeração exata em p = 1/2 para L = 1, 2, 3, Monte Carlo
  determinístico (LCG de semente fixa), massa do maior cluster e
  escala L^(91/48), limiares críticos clássicos (ligação quadrada
  1/2 exato, sítio ≈ 0,592746, favo de mel 1 − 2·sen(π/18)).
- Interface web em buffer de editor clássico (fundo escuro, fonte
  mono, mode-line, cursor em bloco) só em 127.0.0.1:3680; página e
  JSON gerados pelo núcleo Elisp, despachante Python mínimo
  documentado em `src/web.py`.
- 71 verificações numéricas dentro do Emacs Lisp e testes de
  integração em shell, gráfico SVG gerado pelo próprio código e
  conferido byte a byte.
