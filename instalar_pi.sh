#!/usr/bin/env bash
# Instala (ou reinstala do zero) o projeto no Raspberry Pi.
#
# Rode com:
#   curl -fsSL https://raw.githubusercontent.com/GustavoCassimiro9/lcf-visao/main/instalar_pi.sh | bash
#
# O que ele faz:
#   1. desinstala a versao anterior (desliga o servico do botao, para o detector
#      e apaga ~/lcf-visao com o ambiente virtual; a configuracao da lampada em
#      ~/.config/lcf-visao fica)
#   2. instala os pacotes do sistema
#   3. clona o projeto de novo
#   4. cria o ambiente virtual com Python 3.12 (a mediapipe que roda no Pi 3
#      nao tem versao para o Python 3.13 do sistema) e instala as dependencias,
#      incluindo a gpiozero (LED e botao) e a tinytuya (lampada Wi-Fi)
#   5. libera o GPIO para o seu usuario
#   6. testa a lampada Wi-Fi, se ja estiver configurada, ou mostra como ligar o LED
#   7. configura o botao que liga e desliga o detector, abrindo junto com o Raspberry
#
# Pode rodar quantas vezes quiser: cada vez comeca do zero.
set -euo pipefail

PASTA="$HOME/lcf-visao"
CONFIG_LAMPADA="$HOME/.config/lcf-visao"
REPO="https://github.com/GustavoCassimiro9/lcf-visao.git"
PINO_LED="${LED_GPIO:-17}"
PINO_BOTAO="${BOTAO_GPIO:-27}"
USUARIO="$(id -un)"
SERVICO=lcf-visao-botao
ARQUIVO_SERVICO="/etc/systemd/system/$SERVICO.service"

# Com "curl | bash" a entrada do script e o proprio curl, entao a resposta vem do terminal
confirmar() {
    if ! (exec </dev/tty) 2>/dev/null; then
        echo "Sem terminal para confirmar; pulando."
        return 1
    fi
    read -r -p "$1 (ou p + Enter para pular): " resposta </dev/tty
    [ "$resposta" != "p" ]
}

echo
echo "==> 1/7 Desinstalando a versao anterior (pode pedir sua senha)"
# O servico do botao reabriria o detector e segura o pino do botao
if [ -f "$ARQUIVO_SERVICO" ]; then
    sudo systemctl disable --now "$SERVICO" 2>/dev/null || true
    sudo rm -f "$ARQUIVO_SERVICO"
    sudo systemctl daemon-reload
    echo "Servico antigo do botao removido."
fi
# Um detector ainda aberto segura a camera e o pino do LED
pkill -f olho_aberto_fechado.py 2>/dev/null && echo "Detector antigo encerrado." || true
cd "$HOME"
rm -rf "$PASTA"
echo "Pasta $PASTA (com o ambiente virtual antigo) apagada."

# Configuracao antiga no boot usando os mesmos pinos brigaria com o LED ou o botao
CONFIG=/boot/firmware/config.txt
[ -f "$CONFIG" ] || CONFIG=/boot/config.txt
for PINO in "$PINO_LED" "$PINO_BOTAO"; do
    if [ -f "$CONFIG" ] && grep -nE "^[^#]*gpio[a-z_]*=${PINO}([^0-9]|$)" "$CONFIG"; then
        echo "AVISO: a(s) linha(s) acima de $CONFIG usam o GPIO${PINO}, usado pelo projeto."
        echo "       Comente com # (sudo nano $CONFIG) e reinicie o Pi, ou use outro pino (LED_GPIO / BOTAO_GPIO)."
    fi
done

echo
echo "==> 2/7 Instalando pacotes do sistema"
sudo apt update
sudo apt install -y git curl rpicam-apps libgl1 libglib2.0-0
# Para compilar a lgpio (acesso ao GPIO) caso nao exista pacote pronto.
# Se falhar, a gpiozero usa o acesso nativo do Pi 3 e o LED funciona igual.
sudo apt install -y build-essential swig liblgpio-dev \
    || echo "AVISO: nao deu para instalar as ferramentas da lgpio; seguindo sem elas."

echo
echo "==> 3/7 Clonando o projeto"
git clone "$REPO" "$PASTA"
cd "$PASTA"
chmod +x instalar_pi.sh rodar_pi.sh

echo
echo "==> 4/7 Criando o ambiente virtual com Python 3.12 (demora alguns minutos)"
export PATH="$HOME/.local/bin:$PATH"
if ! command -v uv >/dev/null 2>&1; then
    curl -LsSf https://astral.sh/uv/install.sh | sh
fi
uv venv --python 3.12 .venv
uv pip install --python .venv/bin/python -r requirements.txt
uv pip install --python .venv/bin/python lgpio \
    || echo "AVISO: lgpio nao instalou; a gpiozero vai usar o acesso nativo ao GPIO."
# Ja baixa o modelo do MediaPipe, para o primeiro aperto do botao nao esperar o download
.venv/bin/python -c "from olho_aberto_fechado import baixar_modelo; baixar_modelo()" \
    || echo "AVISO: o modelo nao baixou agora; ele sera baixado na primeira vez que o detector rodar."

echo
echo "==> 5/7 Liberando o GPIO para o usuario $USUARIO"
if ! getent group gpio >/dev/null; then
    echo "AVISO: o grupo gpio nao existe neste sistema; se o LED nao acender, rode como root."
elif id -nG "$USUARIO" | grep -qw gpio; then
    echo "O usuario $USUARIO ja esta no grupo gpio."
else
    sudo usermod -aG gpio "$USUARIO"
    echo "Usuario $USUARIO adicionado ao grupo gpio (o rodar_pi.sh ja usa isso sem precisar reiniciar)."
fi

echo
if [ -f "$CONFIG_LAMPADA/devices.json" ]; then
    echo "==> 6/7 Lampada Wi-Fi"
    echo "A lampada ja esta configurada em $CONFIG_LAMPADA e sera usada no lugar do LED."
    if confirmar "Deixe o interruptor da lampada ligado e aperte Enter para piscar ela"; then
        ./rodar_pi.sh testar-lampada || echo "AVISO: o teste da lampada falhou; veja a mensagem acima."
    fi
else
    echo "==> 6/7 Ligacao do LED"
    cat <<TEXTO

  Material: 1 LED, 1 resistor de 220 a 330 ohms (nunca ligue o LED sem ele)
  e 2 jumpers femea-macho (ponta femea no pino do Raspberry, macho na protoboard).

    Raspberry Pi                          Protoboard
    pino 11 (GPIO${PINO_LED}) --jumper--> resistor --> perna LONGA do LED (+)
    pino 9  (GND)    --jumper--------------------> perna CURTA do LED (-)

  Achando os pinos: o pino 1 fica na ponta da barra de pinos oposta as portas
  USB. Os pinos impares ficam na fileira de dentro (virada para o meio da placa):
  contando a partir do pino 1, o pino 9 e o 5o dessa fileira e o pino 11 e o 6o.
  Cuidado para o jumper nao encostar nos pinos 2 e 4 (5V, fileira da beirada).
  O desenho da placa abaixo mostra a mesma coisa.
TEXTO
    if [ "$PINO_LED" != "17" ]; then
        echo "  (Voce escolheu LED_GPIO=$PINO_LED: use esse GPIO no lugar do pino 11.)"
    fi
    .venv/bin/pinout 2>/dev/null || true
    echo
    if confirmar "Monte o circuito e aperte Enter para testar o LED"; then
        LED_GPIO="$PINO_LED" ./rodar_pi.sh testar-led \
            || echo "AVISO: o teste do LED falhou; veja a mensagem acima."
    fi
    echo
    echo "Para usar a lampada Wi-Fi no lugar do LED: ~/lcf-visao/rodar_pi.sh configurar-lampada"
fi

echo
echo "==> 7/7 Botao que liga e desliga o detector"
cat <<TEXTO

  Material: 1 botao de pressao (push button) e 2 jumpers femea-macho.
  Nao precisa de resistor.

    pino 13 (GPIO${PINO_BOTAO}) --jumper--> botao --jumper--> pino 14 (GND)

  O pino 13 e o 7o da fileira de dentro e o pino 14 fica do lado dele, na
  fileira da beirada. Se o botao tiver 4 perninhas, use duas em diagonal.
TEXTO
if [ "$PINO_BOTAO" != "27" ]; then
    echo "  (Voce escolheu BOTAO_GPIO=$PINO_BOTAO: use esse GPIO no lugar do pino 13.)"
fi
echo
if confirmar "Ligue o botao e aperte Enter para testar (15 segundos)"; then
    BOTAO_GPIO="$PINO_BOTAO" ./rodar_pi.sh testar-botao 15 \
        || echo "AVISO: o teste do botao falhou; veja a mensagem acima."
fi

# Servico do sistema: abre o botao.py sempre que o Raspberry liga, mesmo sem
# ninguem logado, e reabre se ele cair
GRUPOS=""
for GRUPO in gpio video; do
    if getent group "$GRUPO" >/dev/null; then
        GRUPOS="$GRUPOS $GRUPO"
    fi
done
GRUPOS="${GRUPOS# }"
sudo tee "$ARQUIVO_SERVICO" >/dev/null <<UNIDADE
[Unit]
Description=lcf-visao: botao que liga e desliga o detector de olhos
After=network-online.target
Wants=network-online.target

[Service]
User=$USUARIO
${GRUPOS:+SupplementaryGroups=$GRUPOS}
WorkingDirectory=$PASTA
Environment=PYTHONUNBUFFERED=1
Environment=BOTAO_GPIO=$PINO_BOTAO
Environment=LED_GPIO=$PINO_LED
ExecStart=$PASTA/.venv/bin/python $PASTA/botao.py
# Ao parar (ou desligar o Raspberry), o SIGTERM vai so para o botao.py, que
# fecha o detector com calma: apaga a luz e libera a camera
KillMode=mixed
TimeoutStopSec=30
Restart=on-failure
RestartSec=10

[Install]
WantedBy=multi-user.target
UNIDADE
sudo systemctl daemon-reload
sudo systemctl enable --now "$SERVICO"
if systemctl is-active --quiet "$SERVICO"; then
    echo "Botao ativo: ja funciona agora e sempre que o Raspberry ligar."
else
    echo "AVISO: o servico do botao nao subiu. Veja o motivo com: ~/lcf-visao/rodar_pi.sh ver-log"
fi

echo
echo "Testando a camera:"
rpicam-hello --list-cameras || true

echo
echo "Pronto! Aperte o botao para ligar o detector e aperte de novo para desligar."
echo "A luz acende apos 5 s de olhos abertos e apaga apos 10 s fechados."
echo
echo "    ~/lcf-visao/rodar_pi.sh ver-log              # acompanha o botao e o detector"
echo "    ~/lcf-visao/rodar_pi.sh testar-botao         # mostra cada aperto do botao"
echo "    ~/lcf-visao/rodar_pi.sh configurar-lampada   # pega a chave da lampada Wi-Fi (uma vez)"
echo "    ~/lcf-visao/rodar_pi.sh testar-lampada       # pisca a lampada"
echo "    ~/lcf-visao/rodar_pi.sh testar-led           # pisca o LED"
echo "    ~/lcf-visao/rodar_pi.sh                      # detector sem o botao (na area de"
echo "                                                 #  trabalho abre a janela da camera)"
