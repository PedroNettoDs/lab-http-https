#!/usr/bin/env bash
#
# setup.sh - prepara o laboratorio HTTP vs HTTPS na VM Ubuntu.
#
# O que faz:
#   1. Instala dependencias (Flask, pyOpenSSL, openssl, tcpdump)
#   2. Gera o certificado auto-assinado (certificate.pem + key.pem), 365 dias
#   3. Cria senha.txt (admin:123456) se nao existir
#   4. Da permissao de execucao aos scripts
#
# Uso:
#   1) Defina o IP da VM no arquivo .env  (copie de .env.example)
#          cp .env.example .env   &&   edite VM_IP
#   2) ./setup.sh
#
#   Alternativa pontual, sem editar o .env:
#          VM_IP=192.168.1.50 ./setup.sh
#
set -euo pipefail

cd "$(dirname "$0")"

# ---- Configuracao (VM_IP) ------------------------------------------------
# Prioridade: variavel de ambiente > arquivo .env > valor padrao.
_CLI_VM_IP="${VM_IP:-}"
if [ -f .env ]; then
    set -a; . ./.env; set +a
fi
VM_IP="${_CLI_VM_IP:-${VM_IP:-192.168.1.100}}"
echo "==> IP da VM (certificado/instrucoes): ${VM_IP}"

echo "==> [1/4] Instalando dependencias (requer sudo)..."
if command -v apt >/dev/null 2>&1; then
    sudo apt update
    # Pacotes da distro: funcionam quando o app roda com sudo (system-wide).
    sudo apt install -y python3 python3-pip python3-flask python3-openssl openssl tcpdump
else
    echo "!! apt nao encontrado. Instale manualmente: python3, flask, pyopenssl, openssl, tcpdump"
fi

echo "==> [2/4] Gerando certificado auto-assinado EC P-256 para CN/IP=${VM_IP} (365 dias)..."
# EC P-256 (prime256v1): certificado pequeno (~850 bytes no total, bem menor que
# RSA 2048) E com compatibilidade universal em navegadores (TLS 1.2 e 1.3).
# OBS: Ed25519 seria ainda menor, mas o Firefox recusa cert Ed25519 no handshake
#      (erro SSL_ERROR_NO_CYPHER_OVERLAP). Por isso o padrao aqui e EC P-256.
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 \
    -keyout key.pem -out certificate.pem \
    -days 365 -nodes \
    -subj "/CN=${VM_IP}" \
    -addext "subjectAltName=IP:${VM_IP}"
chmod 600 key.pem
echo "    -> certificate.pem e key.pem gerados (EC P-256)."

echo "==> [3/4] Verificando senha.txt..."
if [ ! -f senha.txt ]; then
    echo "admin:123456" > senha.txt
    echo "    -> senha.txt criado (admin:123456)."
else
    echo "    -> senha.txt ja existe, mantido."
fi

echo "==> [4/4] Ajustando permissoes dos scripts..."
chmod +x app.py setup.sh capture.sh 2>/dev/null || true

echo
echo "======================================================================"
echo " Setup concluido."
echo
echo " As portas 80 e 443 sao privilegiadas (< 1024), entao rode com sudo:"
echo
echo "     sudo python3 app.py"
echo
echo " Acesse a partir do HOST:"
echo "     http://${VM_IP}/     (HTTP  - texto puro)"
echo "     https://${VM_IP}/    (HTTPS - certificado auto-assinado: aceite o aviso)"
echo "======================================================================"
