#!/usr/bin/env python3
"""Despachante web mínimo do ARA 368.

O Emacs em modo batch não tem servidor HTTP sem pacotes externos,
então este arquivo só escuta em 127.0.0.1 e repassa cada rota ao
núcleo Emacs Lisp (`bin/ara368 pagina` / `bin/ara368 api ...`),
que calcula a página HTML e todo o JSON.  Nenhuma conta de
percolação acontece aqui.
"""
import os
import subprocess
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qsl

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BIN = os.path.join(RAIZ, "bin", "ara368")
ROTAS_API = {"/api/resumo", "/api/grade", "/api/travessia"}


def nucleo(args):
    """Roda o núcleo Elisp e devolve (codigo, stdout)."""
    proc = subprocess.run([BIN] + args, capture_output=True, text=True,
                          timeout=120)
    return proc.returncode, proc.stdout


class Manipulador(BaseHTTPRequestHandler):
    def _responde(self, codigo, corpo, tipo):
        dados = corpo.encode("utf-8")
        self.send_response(codigo)
        self.send_header("Content-Type", tipo)
        self.send_header("Content-Length", str(len(dados)))
        self.end_headers()
        self.wfile.write(dados)

    def do_GET(self):
        url = urlparse(self.path)
        if url.path == "/":
            codigo, corpo = nucleo(["pagina"])
            self._responde(200 if codigo == 0 else 500, corpo,
                           "text/html; charset=utf-8")
        elif url.path in ROTAS_API:
            params = ["%s=%s" % par for par in parse_qsl(url.query)]
            codigo, corpo = nucleo(["api", url.path] + params)
            # núcleo devolve 2 para parâmetro inválido -> HTTP 400
            http = 200 if codigo == 0 else (400 if codigo == 2 else 500)
            self._responde(http, corpo, "application/json; charset=utf-8")
        else:
            self._responde(404, '{"erro": "rota não encontrada"}\n',
                           "application/json; charset=utf-8")

    def _metodo_nao_permitido(self):
        self._responde(405, '{"erro": "método não permitido"}\n',
                       "application/json; charset=utf-8")

    do_POST = _metodo_nao_permitido
    do_PUT = _metodo_nao_permitido
    do_DELETE = _metodo_nao_permitido
    do_PATCH = _metodo_nao_permitido

    def log_message(self, formato, *args):
        sys.stderr.write("ara368 web: %s\n" % (formato % args))


if __name__ == "__main__":
    porta = int(sys.argv[1]) if len(sys.argv) > 1 else 3680
    servidor = ThreadingHTTPServer(("127.0.0.1", porta), Manipulador)
    print("ARA 368 em http://127.0.0.1:%d/ (Ctrl-C para parar)" % porta)
    try:
        servidor.serve_forever()
    except KeyboardInterrupt:
        pass
