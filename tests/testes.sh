#!/bin/sh
# Testes de integração do ARA 368 (além dos testes internos do núcleo).
set -eu
cd "$(dirname "$0")/.."

falhas=0
checa() {
  if [ "$2" = "ok" ]; then echo "ok - $1"; else echo "FALHOU - $1"; falhas=$((falhas+1)); fi
}

versao=$(./bin/ara368 --version 2>/dev/null)
[ "$versao" = "ARA 368 1.0.0" ] && r=ok || r=erro; checa "--version" "$r"

grade=$(./bin/ara368 grade 20 0.59 371 2>/dev/null)
echo "$grade" | grep -q "ocupados 235/400" && r=ok || r=erro; checa "grade ocupados 235" "$r"
echo "$grade" | grep -q "PERCOLA (cluster percolante: 193" && r=ok || r=erro; checa "grade percola 193" "$r"

exato=$(./bin/ara368 exato 3 2>/dev/null)
echo "$exato" | grep -q "197/512" && r=ok || r=erro; checa "exato sitio L=3" "$r"
echo "$exato" | grep -q "2752/4096" && r=ok || r=erro; checa "exato ligacao L=3" "$r"

pc=$(./bin/ara368 pc 2>/dev/null)
echo "$pc" | grep -q "0,592746" && r=ok || r=erro; checa "pc sitio" "$r"
echo "$pc" | grep -q "0,652704" && r=ok || r=erro; checa "pc favo" "$r"

# grafico.svg byte a byte com o arquivo versionado
tmp=$(mktemp /tmp/ara368-grafico-XXXXXX.svg)
./bin/ara368 grafico 2>/dev/null > "$tmp"
cmp -s "$tmp" assets/grafico.svg && r=ok || r=erro; checa "grafico.svg byte a byte" "$r"
rm -f "$tmp"

# API JSON válida e com os valores esperados
api=$(./bin/ara368 api /api/grade l=20 p=0.59 semente=371 2>/dev/null)
echo "$api" | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["ocupados"]==235 and d["percola"] and d["massa_percolante"]==193 and len(d["grade"])==20' \
  && r=ok || r=erro; checa "api grade JSON" "$r"

resumo=$(./bin/ara368 api /api/resumo 2>/dev/null)
echo "$resumo" | python3 -c 'import json,sys; d=json.load(sys.stdin); assert d["pc_ligacao_quadrada"]==0.5 and abs(d["pc_sitio_quadrada"]-0.592746)<1e-6' \
  && r=ok || r=erro; checa "api resumo JSON" "$r"

# parâmetro inválido: código de saída 2
if ./bin/ara368 api /api/grade l=999 2>/dev/null >/dev/null; then r=erro; else
  [ "$?" = "2" ] && r=ok || r=erro
fi
checa "api parâmetro inválido sai com 2" "$r"

pagina=$(./bin/ara368 pagina 2>/dev/null)
echo "$pagina" | grep -q "modeline" && r=ok || r=erro; checa "pagina tem mode-line" "$r"
echo "$pagina" | grep -q "Quando o caminho aparece" && r=ok || r=erro; checa "pagina tem slogan" "$r"

if [ "$falhas" -gt 0 ]; then
  echo "testes de integração: $falhas falha(s)"
  exit 1
fi
echo "testes de integração: todos passaram"
