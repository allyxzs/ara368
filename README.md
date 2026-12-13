# ARA 368 — Teoria da percolação

![logo](assets/logo.svg)

**"Quando o caminho aparece"**

![demo](assets/demo.gif)

Um agente de **teoria da percolação** escrito em **Emacs Lisp**
(modo batch, sem pacotes externos), da família ARA de
[allyxzs](https://github.com/allyxzs). A identidade visual é a de um
buffer de editor clássico: fundo escuro de terminal antigo, fonte
mono, números de linha, cursor em bloco e mode-line — na página
web, no logo, no gráfico e no GIF acima.

![print](assets/print.png)

## O que é percolação?

Imagine uma grade quadrada em que cada sítio está ocupado com
probabilidade *p*, independentemente dos outros. Sítios ocupados
vizinhos (cima/baixo/esquerda/direita) formam *clusters*. Para *p*
pequeno só existem ilhas minúsculas; para *p* grande, um cluster
gigante atravessa a grade de cima a baixo — a grade **percola**.
A transição acontece num limiar crítico *p*<sub>c</sub>, um dos
objetos mais estudados da física estatística e da probabilidade:
é o modelo mais simples de transição de fase geométrica, com
expoentes universais exatos em duas dimensões.

Na **percolação de ligações**, os sítios estão sempre presentes e
quem abre ou fecha com probabilidade *p* são as arestas entre
vizinhos.

## Resultados reais (desta implementação)

| quantidade | valor | como foi obtido |
|---|---|---|
| *p*<sub>c</sub> ligações, rede quadrada | **1/2 = 0,500000** | exato (Kesten, 1980); curva de travessia cruza 0,5 em *p* = 0,5 |
| *p*<sub>c</sub> sítios, rede quadrada | **≈ 0,592746** | valor numérico da literatura; travessia 109/200 nesse *p* (L=16) |
| *p*<sub>c</sub> sítios, rede triangular | **1/2 = 0,500000** | exato |
| *p*<sub>c</sub> ligações, favo de mel | **1 − 2·sen(π/18) ≈ 0,652704** | exato, calculado pelo núcleo |
| dimensão fractal do cluster percolante (2D) | **91/48 ≈ 1,895833** | exato; massa média medida ∝ L^(91/48) |
| sítios L=2, *p*=1/2 | 7/16 = 0,437500 percolam | enumeração exata das 16 configurações |
| sítios L=3, *p*=1/2 | 197/512 = 0,384766 percolam | enumeração exata das 512 configurações |
| ligações L=2, *p*=1/2 | 12/16 = 0,750000 percolam | enumeração exata |
| ligações L=3, *p*=1/2 | 2752/4096 = 0,671875 percolam | enumeração exata |
| grade da demo (L=20, *p*=0,59, semente 371) | 235/400 ocupados, 12 clusters, cluster percolante de **193** sítios | union-find com nós virtuais |
| travessia de sítios L=16, *p*=0,592746 | 109/200 = 0,545 | Monte Carlo, semente 368001 |
| travessia de ligações L=16, *p*=0,50 | 110/200 = 0,550 | Monte Carlo, semente 368002 |
| massa média do maior cluster em *p*<sub>c</sub>, L=64 | 1513,93 (razão 0,5700 para L^(91/48)) | 100 grades, semente 368003 |

![grafico](assets/grafico.svg)

O gráfico é gerado pelo próprio núcleo (`./bin/ara368 grafico`) e
conferido byte a byte nos testes e no CI. As duas curvas de
travessia (L=16, 200 tentativas por ponto) sobem em torno dos
respectivos limiares: ligações em 1/2, sítios em ≈ 0,5927.

## Como rodar

Requer Emacs (qualquer versão recente; desenvolvido com a 29.3):

```sh
sudo apt-get install -y emacs-nox   # Debian/Ubuntu
chmod +x bin/ara368
./bin/ara368 demo
```

O lançador `bin/ara368` procura o Emacs em `$EMACS`, em
`~/emacs-ara368` (extração local dos pacotes, sem instalação
global) ou no `PATH`. Também há `Makefile`:

```sh
make build    # confere a versão
make test     # testes internos (71) + integração
make demo     # demonstração determinística
make grafico  # regenera assets/grafico.svg
make serve    # interface web em http://127.0.0.1:3680/
make clean
```

## Comandos (saída real)

```console
$ ./bin/ara368 --version
ARA 368 1.0.0

$ ./bin/ara368 pc
Limiares críticos de percolação (p_c)
----------------------------------------------------------------
rede quadrada, ligações : 1/2 = 0,500000  (exato, Kesten 1980)
rede quadrada, sítios   : 0,592746  (numérico)
rede triangular, sítios : 1/2 = 0,500000  (exato)
rede favo de mel, lig.  : 1 - 2*sen(pi/18) = 0,652704  (exato)
dimensão fractal (2D)   : 91/48 = 1,895833
expoentes 2D: nu = 4/3, beta = 5/36, gama = 43/18, tau = 187/91

$ ./bin/ara368 exato 3
sítios   L=3, p=1/2: 197/512 configurações percolam = 0,384766
ligações L=3, p=1/2: 2752/4096 configurações percolam = 0,671875 (12 arestas)

$ ./bin/ara368 grade 20 0.59 371
grade de sítios L=20, p=0,5900, semente 371
...#####.#.#.#.##..#
....###.##.####.....
oo.##.#.#####.#.oooo
...
ocupados 235/400 · clusters 12 · maior cluster 193 · PERCOLA (cluster percolante: 193 sítios)

$ ./bin/ara368 sitio 16 0.592746 200 368001
sítios L=16, p=0,592746: travessia 109/200 = 0,545 (semente 368001)

$ ./bin/ara368 ligacao 16 0.5 200 368002
ligações L=16, p=0,500000: travessia 110/200 = 0,550 (semente 368002)

$ ./bin/ara368 escala
Massa média do maior cluster de sítios em p_c ≈ 0,592746
(100 grades por L, semente 368003; teoria: massa ~ L^(91/48))
L=8   massa média     29,11   L^(91/48) =     51,54   razão 0,5649
L=16  massa média    106,66   L^(91/48) =    191,78   razão 0,5561
L=32  massa média    422,16   L^(91/48) =    713,70   razão 0,5915
L=64  massa média   1513,93   L^(91/48) =   2655,93   razão 0,5700
```

Comandos: `demo`, `grade [L] [p] [semente]`,
`sitio [L] [p] [tentativas] [semente]`,
`ligacao [L] [p] [tentativas] [semente]`, `exato [L]`, `pc`,
`escala`, `curva`, `grafico`, `pagina`, `serve [--port 3680]`,
`test`, `--version`, `ajuda`.

## Como funciona

- **Núcleo 100% Emacs Lisp** (`src/ara368.el`, modo batch): grade
  de sítios/ligações, **union-find** com compressão de caminho,
  união por tamanho e nós virtuais de topo e base (percola quando
  topo e base caem no mesmo conjunto), contagem e tamanhos de
  clusters, enumeração exata de todas as configurações em redes
  pequenas, Monte Carlo e geração do SVG e da página HTML.
- **Determinismo**: o sorteio usa um LCG próprio
  (`x ← (1103515245·x + 12345) mod 2^31`, calculado em pedaços de
  15 bits para ficar nos fixnums do Emacs), sempre com semente
  fixa. A demo produz exatamente os mesmos bytes em qualquer
  máquina, e todas as âncoras numéricas foram conferidas numa
  implementação independente em Python antes de serem fixadas nos
  testes.
- **Web**: o Emacs em modo batch não tem servidor HTTP sem pacotes
  externos, então `serve` usa um despachante mínimo em Python
  (`src/web.py`) que só escuta em `127.0.0.1:3680` e repassa cada
  rota ao núcleo Elisp — página HTML e JSON são calculados pelo
  núcleo; nenhuma conta de percolação acontece em Python. O mesmo
  vale para `tools/make_gifs.py`, que só renderiza o GIF/print a
  partir da saída real da demo.

### API JSON

| rota | descrição |
|---|---|
| `GET /` | página do buffer `*ara368*` (HTML gerado pelo núcleo) |
| `GET /api/resumo` | projeto, slogan, versão e limiares |
| `GET /api/grade?l=20&p=0.59&semente=371` | grade de sítios, clusters, se percola |
| `GET /api/travessia?tipo=sitio&l=16&p=0.592746&tentativas=200&semente=368001` | probabilidade de travessia por Monte Carlo |

Parâmetros fora do intervalo devolvem **400**, rotas desconhecidas
**404** e métodos diferentes de GET devolvem **405**. O servidor
escuta somente em `127.0.0.1`.

```console
$ curl -s 'http://127.0.0.1:3680/api/resumo'
{"projeto": "ARA 368", "tema": "teoria da percolação", "slogan": "Quando o caminho aparece", "versao": "1.0.0", "pc_ligacao_quadrada": 0.5, "pc_sitio_quadrada": 0.592746, "pc_ligacao_favo": 0.652704, "dimensao_fractal": 1.895833}
```

## Testes

```sh
make test
```

- **71 verificações internas** no próprio Emacs Lisp
  (`./bin/ara368 test`): sequência do LCG, union-find, enumeração
  exata (7/16, 197/512, 12/16, 2752/4096), extremos *p*=0 e *p*=1,
  grade da demo (235 ocupados, cluster percolante de 193),
  travessias Monte Carlo com sementes fixas, curva do gráfico,
  massa média do maior cluster, constantes clássicas e formatação
  pt-BR.
- **Testes de integração** (`tests/testes.sh`): versão, comandos,
  `grafico.svg` byte a byte, JSON da API e código de saída 2 para
  parâmetro inválido.
- CI no GitHub Actions (`ubuntu-24.04`, `emacs-nox`): testes, demo
  e `grafico.svg` determinístico via `git diff`.

## Estrutura

```
ara368/
├── bin/ara368            lançador (acha o Emacs; serve via despachante)
├── src/
│   ├── ara368.el         núcleo Emacs Lisp completo
│   └── web.py            despachante HTTP mínimo (documentado)
├── tests/testes.sh       testes de integração
├── tools/make_gifs.py    gera demo.gif/print.png da saída real
├── assets/
│   ├── logo.svg
│   ├── demo.gif          GIF da demo (~15 s, no topo deste README)
│   ├── print.png
│   └── grafico.svg       gerado pelo núcleo, byte a byte
├── Makefile
├── CHANGELOG.md
└── LICENSE               MIT
```

## Ressalvas honestas

- O *p*<sub>c</sub> de sítios da rede quadrada (0,592746…) é um
  valor numérico da literatura, não calculado aqui do zero; o que
  o núcleo faz é confirmar o comportamento em torno dele (curva de
  travessia, escala da massa). Os limiares exatos citados (1/2,
  1 − 2·sen(π/18), 91/48) são teoremas clássicos.
- Monte Carlo em Emacs Lisp interpretado é lento comparado a
  linguagens compiladas: a demo leva alguns segundos e a curva do
  gráfico (11 pontos × 2 tipos × 200 grades 16×16) é a parte mais pesada.
  Os limites da API (`l ≤ 60`, `tentativas ≤ 2000`) existem por
  isso.
- A travessia medida é topo–base em grade finita com fronteiras
  abertas; os valores em L finito oscilam em torno do limiar
  infinito, como a própria curva mostra.
- O despachante web em Python é um compromisso documentado: o
  Emacs batch não oferece servidor HTTP sem pacotes externos. Toda
  a matemática, a página e o JSON nascem no núcleo Elisp.

## Licença

MIT — Copyright (c) 2026 allyxzs. Veja [LICENSE](LICENSE).
