#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
Laboratorio educacional: HTTP vs HTTPS.

Sobe DOIS servidores Flask no mesmo processo:
  - HTTP  na porta 80  (texto puro, sem criptografia)
  - HTTPS na porta 443 (TLS com certificado auto-assinado)

Objetivo: capturar o trafego com tcpdump/Wireshark e comparar
o login em texto puro (HTTP) contra o login criptografado (HTTPS).

Uso (precisa de sudo por causa das portas < 1024):
    sudo python3 app.py
"""

import os
import ssl
import threading
from datetime import datetime

from flask import Flask, request

# Diretorio onde este arquivo (e senha.txt / certificados) esta.
BASE_DIR = os.path.dirname(os.path.abspath(__file__))
SENHA_FILE = os.path.join(BASE_DIR, "senha.txt")
CERT_FILE = os.path.join(BASE_DIR, "certificate.pem")
KEY_FILE = os.path.join(BASE_DIR, "key.pem")

app = Flask(__name__)


# ---------------------------------------------------------------------------
# Credenciais
# ---------------------------------------------------------------------------
def carregar_credenciais():
    """Le senha.txt no formato 'usuario:senha' e devolve (usuario, senha)."""
    with open(SENHA_FILE, "r", encoding="utf-8") as f:
        linha = f.read().strip()
    usuario, _, senha = linha.partition(":")
    return usuario, senha


def validar(usuario, senha):
    try:
        u_ok, s_ok = carregar_credenciais()
    except FileNotFoundError:
        print(f"[ERRO] Arquivo de senha nao encontrado: {SENHA_FILE}")
        return False
    return usuario == u_ok and senha == s_ok


# ---------------------------------------------------------------------------
# Log no console
# ---------------------------------------------------------------------------
def logar(protocolo, ip, usuario, sucesso):
    ts = datetime.now().strftime("%Y-%m-%d %H:%M:%S")
    status = "SUCESSO" if sucesso else "FALHA"
    print(f"[{ts}] {protocolo.upper():5s} | IP={ip} | usuario={usuario!r} | {status}",
          flush=True)


# ---------------------------------------------------------------------------
# HTML puro (sem CSS, sem JavaScript)
# ---------------------------------------------------------------------------
def pagina_inicial(host):
    """
    host = IP/hostname da VM (sem porta).
    Cada formulario aponta para um esquema EXPLICITO (http:// e https://),
    assim o botao "HTTP" sempre envia em texto puro e o botao "HTTPS"
    sempre envia criptografado, independente de como esta pagina foi aberta.
    """
    return f"""<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<title>Lab HTTP vs HTTPS</title>
</head>
<body>
<h1>Laboratorio HTTP vs HTTPS</h1>
<p>Faca login pelos dois protocolos e capture o trafego com o Wireshark.</p>

<h2>1) Login via HTTP (texto puro)</h2>
<form action="http://{host}/login-http" method="post">
Usuario: <input type="text" name="username"><br>
Senha: <input type="password" name="password"><br>
<button type="submit">Logar via HTTP</button>
</form>

<h2>2) Login via HTTPS (criptografado)</h2>
<form action="https://{host}/login-https" method="post">
Usuario: <input type="text" name="username"><br>
Senha: <input type="password" name="password"><br>
<button type="submit">Logar via HTTPS</button>
</form>

<hr>
<p>Credenciais do laboratorio: usuario <b>admin</b> / senha <b>123456</b></p>
</body>
</html>"""


def pagina_resultado(protocolo, sucesso, usuario):
    titulo = "Login OK" if sucesso else "Login FALHOU"
    if sucesso:
        corpo = f"<p>Bem-vindo, {usuario}. Autenticado via <b>{protocolo.upper()}</b>.</p>"
    else:
        corpo = "<p>Usuario ou senha invalidos.</p>"
    return f"""<!DOCTYPE html>
<html>
<head>
<meta charset="utf-8">
<title>{titulo}</title>
</head>
<body>
<h1>{titulo}</h1>
{corpo}
<p><a href="/">Voltar</a></p>
</body>
</html>"""


# ---------------------------------------------------------------------------
# Rotas
# ---------------------------------------------------------------------------
@app.route("/")
def index():
    # request.host pode vir com porta; pegamos so o host/IP.
    host = request.host.split(":")[0]
    return pagina_inicial(host)


@app.route("/login-http", methods=["POST"])
def login_http():
    usuario = request.form.get("username", "")
    senha = request.form.get("password", "")
    sucesso = validar(usuario, senha)
    logar("http", request.remote_addr, usuario, sucesso)
    return pagina_resultado("http", sucesso, usuario)


@app.route("/login-https", methods=["POST"])
def login_https():
    usuario = request.form.get("username", "")
    senha = request.form.get("password", "")
    sucesso = validar(usuario, senha)
    logar("https", request.remote_addr, usuario, sucesso)
    return pagina_resultado("https", sucesso, usuario)


# ---------------------------------------------------------------------------
# Dois servidores no mesmo processo (threads separadas)
# ---------------------------------------------------------------------------
def rodar_http():
    app.run(host="0.0.0.0", port=80, threaded=True,
            debug=False, use_reloader=False)


def rodar_https():
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    ctx.load_cert_chain(certfile=CERT_FILE, keyfile=KEY_FILE)

    # --- Decriptacao no Wireshark (opcional, so para o laboratorio) ---------
    # Nosso TLS usa ECDHE/TLS 1.3 (forward secrecy): a chave privada key.pem
    # NAO decripta o trafego capturado. Para decriptar, o Wireshark precisa das
    # CHAVES DE SESSAO. Se a variavel SSLKEYLOGFILE estiver definida, o servidor
    # grava essas chaves nela (formato NSS Key Log) para cada conexao HTTPS.
    #   Ative com:  sudo env SSLKEYLOGFILE="$PWD/sslkeys.log" python3 app.py
    # Esse arquivo e SENSIVEL (permite decriptar o trafego) -> nao versionar.
    keylog = os.environ.get("SSLKEYLOGFILE")
    if keylog:
        ctx.keylog_filename = keylog
        print(f"[TLS] Chaves de sessao sendo gravadas em: {keylog}", flush=True)

    app.run(host="0.0.0.0", port=443, ssl_context=ctx, threaded=True,
            debug=False, use_reloader=False)


if __name__ == "__main__":
    if not os.path.exists(SENHA_FILE):
        raise SystemExit(f"[ERRO] Crie o arquivo {SENHA_FILE} (formato usuario:senha).")
    if not (os.path.exists(CERT_FILE) and os.path.exists(KEY_FILE)):
        raise SystemExit("[ERRO] certificate.pem/key.pem nao encontrados. "
                         "Rode ./setup.sh primeiro.")

    print("=" * 60)
    print(" Lab HTTP vs HTTPS")
    print("  HTTP  -> porta 80   http://<IP-da-VM>/")
    print("  HTTPS -> porta 443  https://<IP-da-VM>/")
    print(" Ctrl+C para encerrar.")
    print("=" * 60, flush=True)

    # HTTP roda em thread de fundo; HTTPS roda na thread principal.
    t_http = threading.Thread(target=rodar_http, daemon=True)
    t_http.start()
    rodar_https()
