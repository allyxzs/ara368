#!/usr/bin/env python3
"""Gera assets/demo.gif e assets/print.png (820x460) a partir da
saída REAL de `./bin/ara368 demo`, no visual de buffer de editor
clássico (fundo escuro, fonte mono, mode-line, cursor em bloco).
Python aqui é só renderização de imagem; a conta é do núcleo Elisp.
"""
import os
import subprocess
import sys

from PIL import Image, ImageDraw, ImageFont

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LARG, ALT = 820, 460
FUNDO = (22, 22, 22)
TEXTO = (216, 211, 195)
TITULO = (232, 227, 211)
APAGADO = (154, 149, 138)
LINHA_NUM = (95, 90, 78)
VERDE = (127, 176, 105)
OURO = (201, 162, 39)
BARRA = (43, 43, 43)
MODELINE = (58, 58, 58)


def fonte(tamanho):
    for caminho in ("/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf",
                    "/usr/share/fonts/truetype/noto/NotoSansMono-Regular.ttf"):
        if os.path.exists(caminho):
            return ImageFont.truetype(caminho, tamanho)
    return ImageFont.load_default()


FONTE = fonte(14)
FONTE_PEQUENA = fonte(13)
ALT_LINHA = 19
VISIVEIS = 19  # linhas do buffer por quadro


def cor_da_linha(linha):
    if linha.startswith("ARA 368"):
        return TITULO
    if linha.startswith('"Quando'):
        return OURO
    if "PERCOLA" in linha:
        return VERDE
    if set(linha) <= set("#o."):
        return None  # grade: cor por caractere
    return TEXTO


def quadro(linhas, cursor=True):
    img = Image.new("RGB", (LARG, ALT), FUNDO)
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, LARG, 28], fill=BARRA)
    d.text((14, 7), "Emacs — *ara368* — ./bin/ara368 demo",
           font=FONTE_PEQUENA, fill=TITULO)
    y = 40
    for i, linha in enumerate(linhas):
        d.text((10, y), "%3d" % (i + 1), font=FONTE_PEQUENA, fill=LINHA_NUM)
        cor = cor_da_linha(linha)
        if cor is None:
            x = 52
            for ch in linha:
                c = VERDE if ch == "#" else (APAGADO if ch == "o" else (70, 70, 64))
                d.text((x, y), ch, font=FONTE, fill=c)
                x += 9
        else:
            d.text((52, y), linha, font=FONTE, fill=cor)
        y += ALT_LINHA
    if cursor:
        d.rectangle([52, y + 2, 61, y + 18], fill=TITULO)
    d.rectangle([0, ALT - 30, LARG, ALT], fill=MODELINE)
    d.text((14, ALT - 22),
           "-UUU:----F1  *ara368*   All   (Percolação)  p_c sítio 0,5927  p_c ligação 1/2",
           font=FONTE_PEQUENA, fill=TITULO)
    return img


def main():
    saida = subprocess.run([os.path.join(RAIZ, "bin", "ara368"), "demo"],
                           capture_output=True, text=True, check=True).stdout
    linhas = [l[:78] for l in saida.rstrip("\n").split("\n")]
    # quadros: revela 3 linhas por vez, rolando quando passa da tela
    quadros, duracoes = [], []
    mostradas = 0
    while mostradas < len(linhas):
        mostradas = min(len(linhas), mostradas + 3)
        inicio = max(0, mostradas - VISIVEIS)
        quadros.append(quadro(linhas[inicio:mostradas]))
        duracoes.append(650)
    # segura o quadro final
    quadros.append(quadro(linhas[-VISIVEIS:], cursor=True))
    duracoes.append(2000)
    gif = os.path.join(RAIZ, "assets", "demo.gif")
    quadros[0].save(gif, save_all=True, append_images=quadros[1:],
                    duration=duracoes, loop=0)
    # print: a grade percolante em destaque (linhas da demo)
    idx = next(i for i, l in enumerate(linhas) if l.startswith("grade de sítios"))
    print_png = os.path.join(RAIZ, "assets", "print.png")
    quadro(linhas[idx - 1:idx - 1 + VISIVEIS]).save(print_png)
    print("demo.gif: %d quadros, %.1fs" % (len(quadros), sum(duracoes) / 1000))
    print("print.png gerado")


if __name__ == "__main__":
    sys.exit(main())
