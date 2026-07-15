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
#   ./setup.sh                 # usa IP padrao 192.168.1.100 no certificado
#   VM_IP=192.168.1.50 ./setup.sh   # define o IP da VM para o certificado
#
set -euo pipefail

cd "$(dirname "$0")"

# IP da VM usado no CN/SAN do certificado. Ajuste para o IP real da sua VM.
VM_IP="${VM_IP:-192.168.1.100}"

echo "==> [1/4] Instalando dependencias (requer sudo)..."
if command -v apt >/dev/null 2>&1; then
    sudo apt update
    # Pacotes da distro: funcionam quando o app roda com sudo (system-wide).
    sudo apt install -y python3 python3-pip python3-flask python3-openssl openssl tcpdump
else
    echo "!! apt nao encontrado. Instale manualmente: python3, flask, pyopenssl, openssl, tcpdump"
fi

echo "==> [2/4] Gerando certificado auto-assinado Ed25519 para CN/IP=${VM_IP} (365 dias)..."
# Ed25519: chave/certificado bem menores que RSA (arquivos com poucas linhas),
# ainda modernos e seguros em TLS 1.3. Subject reduzido a CN + SAN com o IP.
openssl req -x509 -newkey ed25519 \
    -keyout key.pem -out certificate.pem \
    -days 365 -nodes \
    -subj "/CN=${VM_IP}" \
    -addext "subjectAltName=IP:${VM_IP}"
chmod 600 key.pem
echo "    -> certificate.pem e key.pem gerados (Ed25519, poucos bytes)."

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
