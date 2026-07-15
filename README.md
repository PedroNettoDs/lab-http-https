# Laboratório de Segurança de Rede — HTTP vs HTTPS

Laboratório educacional para **comparar tráfego em texto puro (HTTP) contra tráfego criptografado (HTTPS)** capturando os pacotes reais com `tcpdump`/Wireshark.

O mesmo processo Flask sobe **dois servidores ao mesmo tempo**:

| Protocolo | Porta | Endpoint de login | O que se vê na captura |
|-----------|-------|-------------------|------------------------|
| HTTP      | 80    | `/login-http`     | usuário e senha **em texto puro** |
| HTTPS     | 443   | `/login-https`    | handshake TLS + dados **criptografados** |

> ⚠️ **Uso exclusivamente educacional / laboratório fechado.** A senha `admin:123456` é proposital e fraca, o certificado é auto-assinado e o servidor é o de desenvolvimento do Flask. **Nada disso deve ir para produção nem para uma rede pública.**

---

## Arquivos do projeto

```
app.py            Servidor Flask (HTTP:80 + HTTPS:443 no mesmo processo)
senha.txt         Credenciais no formato usuario:senha  (admin:123456)
certificate.pem   Certificado auto-assinado (gerado pelo setup.sh)
key.pem           Chave privada do certificado (gerada pelo setup.sh)
setup.sh          Instala dependências e gera o certificado
capture.sh        Roda o tcpdump e salva .pcap para abrir no Wireshark
README.md         Este guia
```

---

## Topologia do laboratório

```
   HOST (seu PC)                         VM Ubuntu 26.05 (KVM, rede bridge)
 +----------------+                     +-------------------------------+
 |  navegador     |   HTTP  (porta 80)  |  app.py  (sudo python3)       |
 |  curl          | ------------------> |    - servidor HTTP  :80       |
 |  Wireshark     |   HTTPS (porta 443) |    - servidor HTTPS :443      |
 |  (captura)     | <-----------------> |  tcpdump / capture.sh         |
 +----------------+                     +-------------------------------+
        IP do host                            IP fixo: 192.168.1.100
```

A rede **bridge** do KVM coloca a VM na mesma LAN do host, então o host acessa a VM por um IP normal da rede (ex.: `192.168.1.100`). Você pode capturar o tráfego **no host** (interface que fala com a VM) e/ou **na VM** (`capture.sh`).

---

## Passo 1 — Preparar a VM

### 1.1 Descobrir / fixar o IP da VM

Na VM:

```bash
ip -br addr        # lista as interfaces e IPs
```

Anote o IP da interface bridged (neste guia usamos **`192.168.1.100`**). Se o seu IP for outro, use o seu em todos os comandos abaixo.

Para o certificado bater com o IP, exporte antes de rodar o setup:

```bash
export VM_IP=192.168.1.100
```

### 1.2 Copiar os arquivos para a VM

Copie a pasta inteira para a VM (via `scp`, pasta compartilhada, git, etc.). Exemplo com `scp` a partir do host:

```bash
scp -r lab-http-https/ usuario@192.168.1.100:~/
```

### 1.3 Rodar o setup

Na VM, dentro da pasta:

```bash
cd ~/lab-http-https
chmod +x setup.sh
VM_IP=192.168.1.100 ./setup.sh
```

O `setup.sh`:
1. instala `python3-flask`, `python3-openssl`, `openssl` e `tcpdump`;
2. gera `certificate.pem` + `key.pem` (válidos por **365 dias**, com o IP no CN e no SubjectAltName);
3. cria `senha.txt` (se não existir);
4. dá permissão de execução aos scripts.

---

## Passo 2 — Subir o servidor

As portas **80 e 443 são privilegiadas (< 1024)**, então é obrigatório `sudo`:

```bash
sudo python3 app.py
```

Saída esperada no console:

```
============================================================
 Lab HTTP vs HTTPS
  HTTP  -> porta 80   http://<IP-da-VM>/
  HTTPS -> porta 443  https://<IP-da-VM>/
 Ctrl+C para encerrar.
============================================================
```

A cada login, o console mostra um log:

```
[2026-07-15 00:52:36] HTTP  | IP=192.168.1.50 | usuario='admin' | SUCESSO
[2026-07-15 00:53:01] HTTPS | IP=192.168.1.50 | usuario='admin' | FALHA
```

Deixe este terminal aberto.

---

## Passo 3 — Iniciar a captura de pacotes

### Opção A — Capturar na VM (servidor)

Em **outro terminal** da VM, antes de fazer login:

```bash
cd ~/lab-http-https
chmod +x capture.sh
./capture.sh both        # captura portas 80 e 443
# ou:  ./capture.sh http     (só porta 80)
# ou:  ./capture.sh https    (só porta 443)
```

Escolher a interface (padrão é `any`):

```bash
IFACE=enp1s0 ./capture.sh both     # veja o nome com: ip -br addr
```

Os arquivos ficam em `./captures/http_https_AAAAMMDD_HHMMSS.pcap`. Pare com **Ctrl+C**.

### Opção B — Capturar no host (cliente)

No host, capturando a interface que conversa com a VM (ex.: `br0`, `virbr0` ou a placa física):

```bash
# HTTP + HTTPS entre o host e a VM
sudo tcpdump -i <interface> -s 0 -w lab_host.pcap 'host 192.168.1.100 and (tcp port 80 or tcp port 443)'
```

Descubra a interface certa com `ip -br addr` (host) e teste um `ping 192.168.1.100`.

---

## Passo 4 — Fazer os logins

Com a captura rodando, gere tráfego. Duas formas:

### Pelo navegador (no host)

- HTTP:  `http://192.168.1.100/`  → preencha `admin` / `123456` → **Logar via HTTP**
- HTTPS: `https://192.168.1.100/` → o navegador vai **avisar sobre o certificado auto-assinado**. Isso é **esperado**; escolha *Avançar / Aceitar o risco* → preencha → **Logar via HTTPS**

> A página inicial tem os dois botões. O botão HTTP sempre envia para `http://.../login-http` e o botão HTTPS sempre para `https://.../login-https`, independente de como a página foi aberta.

### Por `curl` (captura mais limpa e determinística)

```bash
# HTTP - credenciais em texto puro
curl -X POST http://192.168.1.100/login-http  -d "username=admin&password=123456"

# HTTPS - -k aceita o certificado auto-assinado
curl -k -X POST https://192.168.1.100/login-https -d "username=admin&password=123456"
```

Depois de gerar o tráfego, volte ao terminal do `tcpdump` e pare com **Ctrl+C**.

---

## Passo 5 — Analisar no Wireshark

Abra o arquivo capturado:

```bash
wireshark captures/http_https_AAAAMMDD_HHMMSS.pcap
```

### HTTP (porta 80) — tudo visível

1. Filtro de exibição: `http`
2. Ache o pacote `POST /login-http`.
3. **Botão direito → Follow → HTTP Stream** (ou TCP Stream).
4. Você verá o corpo da requisição **em texto puro**:

   ```
   POST /login-http HTTP/1.1
   Host: 192.168.1.100
   Content-Type: application/x-www-form-urlencoded
   ...
   username=admin&password=123456      <-- SENHA EXPOSTA
   ```

   Dica: `Editar → Localizar pacote → String → "password"` acha a senha na hora.

### HTTPS (porta 443) — criptografado

1. Filtro de exibição: `tls`
2. Você verá o **handshake TLS**: `Client Hello`, `Server Hello`, `Certificate`, troca de chaves, etc.
3. Os dados da aplicação aparecem como `Application Data` — **conteúdo ilegível/criptografado**.
4. **Follow → TCP Stream** mostra bytes embaralhados; **não há** `username`/`password` legível.
5. No `Client Hello`/`Server Hello` dá para ver a versão TLS (ex.: **TLS 1.3**) e o cipher suite negociado (ex.: `TLS_AES_256_GCM_SHA384`).

---

## O que o laboratório demonstra

| Aspecto | HTTP (porta 80) | HTTPS (porta 443) |
|--------|------------------|-------------------|
| Credenciais na captura | **Visíveis em texto puro** | Criptografadas (ilegíveis) |
| Handshake TLS | Não existe | `Client Hello` / `Server Hello` / `Certificate` |
| Filtro Wireshark | `http` | `tls` |
| Follow Stream | Mostra `username=admin&password=123456` | Mostra `Application Data` embaralhado |
| Risco | Qualquer um na rede lê a senha | Interceptador só vê tráfego cifrado |

**Conclusão:** em HTTP qualquer pessoa com acesso ao caminho de rede (mesmo switch/roteador, Wi-Fi, etc.) captura usuário e senha. Em HTTPS o TLS protege o conteúdo mesmo que os pacotes sejam capturados.

---

## Regerar o certificado manualmente

O `setup.sh` já faz isso, mas se precisar refazer à mão (validade de **365 dias**):

```bash
# Ed25519: arquivos minusculos (~645 bytes no total), modernos e seguros em TLS 1.3
openssl req -x509 -newkey ed25519 \
  -keyout key.pem -out certificate.pem \
  -days 365 -nodes \
  -subj "/CN=192.168.1.100" \
  -addext "subjectAltName=IP:192.168.1.100"
chmod 600 key.pem
```

> **Por que os arquivos são tão pequenos?** O tamanho vem do algoritmo da chave, não do laboratório. Ed25519 gera `key.pem` com uma única linha de base64 e `certificate.pem` com poucas linhas — bem menor que RSA 2048 (que ficava em ~3 KB no total), sem perder segurança. Se algum navegador antigo recusar Ed25519, troque `-newkey ed25519` por `-newkey ec -pkeyopt ec_paramgen_curve:prime256v1` (EC P-256, também pequeno e de compatibilidade máxima).

Conferir o certificado gerado:

```bash
openssl x509 -in certificate.pem -noout -subject -dates -ext subjectAltName
```

---

## Solução de problemas

| Sintoma | Causa provável | Solução |
|--------|----------------|---------|
| `Permission denied` ao subir | Portas 80/443 exigem root | Use `sudo python3 app.py` |
| `Address already in use` | Outra coisa usa a porta 80/443 | `sudo ss -ltnp | grep -E ':80|:443'` e finalize o processo |
| Navegador bloqueia o HTTPS | Certificado auto-assinado | **Esperado** — aceite/avance o aviso, ou use `curl -k` |
| Host não acessa a VM | Rede bridge / firewall | `ping 192.168.1.100`; confira o IP com `ip -br addr`; verifique o `ufw` |
| `.pcap` vazio | Interface errada no tcpdump | Use `-i any` ou a interface correta (`ip -br addr`) |
| `ModuleNotFoundError: flask` | Dependência não instalada | Rode `./setup.sh` (usa `apt install python3-flask`) |

---

## Requisitos

- Ubuntu (testado no alvo 26.05) com KVM em rede **bridge**
- Python 3.8+
- Flask, pyOpenSSL, OpenSSL, tcpdump (instalados pelo `setup.sh`)
- Wireshark no host (ou na VM) para abrir os `.pcap`
- Acesso `sudo` na VM (portas privilegiadas + tcpdump)
