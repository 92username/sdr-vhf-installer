# sdr-vhf-installer

Instalação de um clique para escutar VHF aeronáutico no Linux (Debian/Ubuntu) com
**SDR++** e **Gqrx**, já com as frequências do Rio de Janeiro salvas como favoritas —
AM, banda de 10 kHz, pronto para voz.

Feito para dongle **RTL-SDR (RTL2832U)**. A máquina não precisa de nada além disso.

## Instalação

```bash
git clone https://github.com/92username/sdr-vhf-installer.git
cd sdr-vhf-installer
./install-sdr.sh
```

O script pede sudo só para instalar pacotes. Ao terminar, abra os apps e clique em
*Start* — os favoritos já estão lá.

### Opções

```
--no-sdrpp          não instala o SDR++
--no-gqrx           não instala o Gqrx
--bookmarks-only    só grava os favoritos (não instala nada)
-y, --yes           não pergunta nada
--check             no fim, testa o dongle com rtl_test por 8 s
```

## Frequências incluídas (lista `SBJR`)

| Nome | Frequência | Modo | Largura |
|---|---|---|---|
| TORRE 118.400 | 118.400 MHz | AM | 10 kHz |
| GND 121.600 | 121.600 MHz | AM | 10 kHz |
| PRAIA 123.625 | 123.625 MHz | AM | 10 kHz |
| RIO 1 133.300 | 133.300 MHz | AM | 10 kHz |
| RIO 2 126.200 | 126.200 MHz | AM | 10 kHz |
| RIO 3 126.200 | 126.200 MHz | AM | 10 kHz |
| CENTRO 133.500 | 133.500 MHz | AM | 10 kHz |

> RIO 2 e RIO 3 estão em 126.200 MHz nos dados recebidos — ficaram duplicadas de
> propósito, cada uma com seu nome. Se uma delas for outro canal, edite o nome e a
> frequência direto no app (Frequency Manager no SDR++, painel Bookmarks no Gqrx).

## O que o script faz

1. `apt-get update` e utilitários base (`rtl-sdr`, `curl`, `ca-certificates`, `libusb`).
2. **SDR++**: baixa o `.deb` oficial do release *nightly* (`AlexandreRouma/SDRPlusPlus`)
   correspondente à sua distro (Debian 11/12/13/sid, Ubuntu 20.04/22.04/24.04/26.04) e
   instala com `apt-get install ./arquivo.deb`, que resolve as dependências sozinho.
   Aproximadamente 2 MB de download; o resto vem dos repositórios.
3. **Gqrx**: `apt-get install --no-install-recommends gqrx-sdr`. O `--no-install-recommends`
   é o que mantém a instalação leve: 36 pacotes em vez de 208 (evita `soapysdr-module-all`,
   `xtrx-dkms`, `uhd-host`, firmwares de bladeRF etc. que você não usa).
4. Grava os favoritos em:
   - `~/.config/sdrpp/frequency_manager_config.json`
   - `~/.config/gqrx/bookmarks.csv`
   Arquivos existentes são preservados em `.bak.<data-hora>`.
5. Adiciona o usuário ao grupo `plugdev` se necessário (regra udev do `rtl-sdr`).
   **Faça logout/login** para valer.

## Peso e desempenho

- **SDR++** é leve: binário nativo, ~2 MB de pacote, uns 100–200 MB de RAM com FFT de
  64k rodando. É a escolha para máquinas modestas.
- **Gqrx** carrega GNU Radio e SoapySDR: ~300 MB de disco e uso de CPU maior, mas nada
  que atrapalhe em um dual-core com 4 GB. O script não instala os módulos de hardware
  que você não tem, que é onde a instalação padrão incha.
- Ambos mantêm o dongle em 2 MSPS, suficiente para voz AM com folga.

## Requisitos

- Debian 11/12/13, Ubuntu 20.04+ (x86_64 ou arm64).
- Dongle RTL-SDR conectado (o script funciona sem ele; só não haverá sinal).
- Sessão gráfica X11 ou Wayland.

## Solução de problemas

**O app abre mas não recebe nada**
No SDR++: menu *Source* → *RTL-SDR Source* → *Start*. No Gqrx: selecione o dispositivo
de entrada e *Start DSP*. Sem isso o app fica só mostrando a linha de ruído.

**"Failed to open device" / permissão negada**
```bash
id -Gn | grep plugdev          # precisa aparecer
sudo usermod -aG plugdev "$USER"
```
Depois saia da sessão e entre de novo (ou reinicie). Confira com `rtl_test -s 2048000`.

**SDR++ some no Wayland**
Rode com `DISPLAY=:0 sdrpp` numa sessão X11/Wayland ativa, ou `GDK_BACKEND=x11`.

**Quero trocar/limpar os favoritos**
Edite a lista dentro do app e salve; ou apague os `.bak.*` e rode de novo
`./install-sdr.sh --bookmarks-only`.

**Desinstalar**
```bash
sudo apt-get remove --purge sdrpp gqrx-sdr
rm -rf ~/.config/sdrpp ~/.config/gqrx
```

## Estrutura

```
install-sdr.sh                        # instalador
data/sdrpp-frequency_manager_config.json   # favoritos do SDR++
data/gqrx-bookmarks.csv                    # favoritos do Gqrx
```

## Licença

MIT — veja [LICENSE](LICENSE).
