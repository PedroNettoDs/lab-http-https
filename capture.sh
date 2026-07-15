#!/usr/bin/env bash
#
# capture.sh - captura o trafego do laboratorio com tcpdump e salva em .pcap
#              para abrir no Wireshark.
#
# Uso:
#   ./capture.sh            # captura HTTP + HTTPS (portas 80 e 443)
#   ./capture.sh http       # captura apenas HTTP  (porta 80)
#   ./capture.sh https      # captura apenas HTTPS (porta 443)
#
# Escolher a interface (padrao: "any", captura todas):
#   IFACE=enp1s0 ./capture.sh
#
# Rode em um terminal ANTES de fazer o login no navegador/curl.
# Pare a captura com Ctrl+C; o arquivo .pcap fica em ./captures/
#
set -euo pipefail

cd "$(dirname "$0")"

IFACE="${IFACE:-any}"     # interface de rede; use "ip -br addr" para listar
MODE="${1:-both}"         # http | https | both
OUTDIR="./captures"
mkdir -p "$OUTDIR"
TS="$(date +%Y%m%d_%H%M%S)"

case "$MODE" in
    http)
        FILTER='tcp port 80'
        OUT="$OUTDIR/http_${TS}.pcap"
        ;;
    https)
        FILTER='tcp port 443'
        OUT="$OUTDIR/https_${TS}.pcap"
        ;;
    both)
        FILTER='tcp port 80 or tcp port 443'
        OUT="$OUTDIR/http_https_${TS}.pcap"
        ;;
    *)
        echo "Uso: $0 [http|https|both]"
        exit 1
        ;;
esac

echo "======================================================================"
echo " Capturando trafego"
echo "   modo      : $MODE"
echo "   interface : $IFACE"
echo "   filtro    : $FILTER"
echo "   arquivo   : $OUT"
echo
echo " Faca o login agora. Pressione Ctrl+C para parar a captura."
echo "======================================================================"

# -s 0 : captura o pacote inteiro (sem truncar), essencial para ver o payload.
# tcpdump precisa de root.
sudo tcpdump -i "$IFACE" -s 0 -w "$OUT" $FILTER

echo
echo "Captura salva em: $OUT"
echo "Abra no Wireshark:  wireshark $OUT"
