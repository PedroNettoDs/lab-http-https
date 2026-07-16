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
.env.example      Modelo de configuração (VM_IP, IFACE) — versionado
.env              Sua config local (cópia de .env.example) — fora do git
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

Configure esse IP **uma vez** no arquivo `.env` (o `setup.sh` e o `capture.sh` leem dele):

```bash
cp .env.example .env
nano .env            # ajuste VM_IP=<ip-da-sua-vm> e, se quiser, IFACE=<interface>
```

O `.env` fica fora do git (é config da sua máquina). A ordem de prioridade é: **variável de ambiente > `.env` > padrão**. Ou seja, dá pra sobrescrever pontualmente sem editar o arquivo:

```bash
VM_IP=192.168.1.50 ./setup.sh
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

### Como parar o servidor

O `setup.sh` **não** roda nenhum serviço — ele só prepara o ambiente e termina sozinho. Quem fica rodando é o `sudo python3 app.py`. Para encerrá-lo:

- **No mesmo terminal:** pressione **Ctrl+C**. Isso derruba os dois servidores (HTTP e HTTPS) de uma vez, porque o HTTP roda numa thread-daemon do mesmo processo.

- **Se perdeu o terminal / rodou em segundo plano:** localize e finalize o processo.

  ```bash
  # ver quem esta ocupando as portas 80 e 443
  sudo ss -ltnp | grep -E ':80|:443'

  # conferir o processo do app antes de matar
  pgrep -af "python3 app.py"

  # encerrar
  sudo pkill -f "python3 app.py"
  ```

Para parar a **captura** (`capture.sh` / `tcpdump`), também é **Ctrl+C** no terminal da captura — o `.pcap` é fechado e fica salvo em `captures/`.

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

## Bônus — Decriptar o HTTPS no Wireshark

Até aqui o HTTPS aparece como `Application Data` ilegível. Dá para **decriptá-lo no Wireshark**, mas com um detalhe conceitual importante.

### Por que a chave privada (`key.pem`) NÃO basta

O certificado é EC P-256 e negocia **ECDHE** (TLS 1.2) ou **TLS 1.3** — ambos com *forward secrecy*: cada conexão gera chaves efêmeras que **não derivam** da `key.pem`. Entregar a chave privada ao Wireshark **não decripta** a captura (isso só funcionaria com cifras RSA antigas, sem forward secrecy). É justamente o que torna o HTTPS moderno resistente.

A saída é dar ao Wireshark as **chaves de sessão** de uma das pontas, no formato *NSS Key Log* (`SSLKEYLOGFILE`).

### 1. Gerar o arquivo de chaves de sessão

**Opção A — pelo servidor (recomendada neste lab).** O `app.py` grava as chaves se a variável `SSLKEYLOGFILE` estiver definida. Suba o servidor assim (o `env` garante que a variável sobreviva ao `sudo`):

```bash
sudo env SSLKEYLOGFILE="$PWD/sslkeys.log" python3 app.py
```

Cada acesso HTTPS passa a acrescentar linhas em `sslkeys.log`.

**Opção B — pelo cliente (navegador/curl).** Não precisa mudar o servidor; quem loga registra as chaves:

```bash
# navegador (feche o Firefox e reabra a partir deste comando)
SSLKEYLOGFILE=~/sslkeys.log firefox

# ou via curl
SSLKEYLOGFILE=~/sslkeys.log curl -k https://192.168.1.100/login-https -d "username=admin&password=123456"
```

> O `.pcap` e o `sslkeys.log` precisam estar **na mesma máquina** para o Wireshark decriptar. Mais simples: capture (`capture.sh https`) e rode o servidor na VM, e abra os dois na VM — ou copie ambos com `scp` para onde estiver o Wireshark.

### 2. Capturar e gerar tráfego

Com o servidor já registrando as chaves, em outro terminal:

```bash
./capture.sh https        # captura na porta 443
```

Faça o login HTTPS (navegador ou `curl -k ...`) e pare a captura com **Ctrl+C**.

### 3. Apontar o Wireshark para as chaves

**Edit → Preferences → Protocols → TLS → (Pre)-Master-Secret log filename** → selecione o `sslkeys.log` → **OK**.

### 4. Ver as credenciais decriptadas

1. Abra o `.pcap`.
2. Filtro de exibição: `http` (o Wireshark agora remonta o HTTP de dentro do TLS).
3. Ache o `POST /login-https` → **botão direito → Follow → HTTP Stream**.
4. Aparece o corpo **em texto puro**, decriptado a partir da captura criptografada:
   ```
   POST /login-https HTTP/1.1
   ...
   username=admin&password=123456
   ```

Para provar o ponto: limpe o campo `sslkeys.log` nas preferências e reabra — volta a ser `Application Data` ilegível.

> **Por que isso não quebra o HTTPS na vida real?** As chaves de sessão só existem nas pontas (cliente e servidor). Um atacante no meio do caminho **não** as tem — ele só captura o `Application Data`. Aqui você decripta porque **controla uma das pontas** do laboratório. O `sslkeys.log` é sensível: quem o tiver decripta a captura, então trate-o como segredo (ele está no `.gitignore`).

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
# EC P-256: ~850 bytes no total (bem menor que RSA 2048) e compativel com todos os navegadores
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 \
  -keyout key.pem -out certificate.pem \
  -days 365 -nodes \
  -subj "/CN=192.168.1.100" \
  -addext "subjectAltName=IP:192.168.1.100"
chmod 600 key.pem
```

> **Por que EC P-256 e não algo menor?** O tamanho do certificado vem do algoritmo da chave. EC P-256 já deixa os arquivos bem menores que RSA 2048 (~850 bytes contra ~3 KB no total) **sem perder compatibilidade** — funciona em TLS 1.2 e 1.3 em qualquer navegador. O Ed25519 seria menor ainda (~645 bytes), mas **o Firefox recusa certificado Ed25519** e devolve `SSL_ERROR_NO_CYPHER_OVERLAP` no handshake; por isso o padrão do laboratório é EC P-256.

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
| `SSL_ERROR_NO_CYPHER_OVERLAP` (Firefox) | Certificado com algoritmo que o navegador não aceita (ex.: Ed25519) | Regere o certificado como **EC P-256** (comando acima) e reinicie o `app.py` — é o padrão do `setup.sh` |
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
