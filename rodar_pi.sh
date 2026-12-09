#!/usr/bin/env bash
# Roda o detector com a camera CSI do Raspberry Pi. A luz acende depois de 5 s
# com os olhos abertos e apaga depois de 10 s com os olhos fechados. A luz e a
# lampada Wi-Fi, se estiver configurada, ou o LED da protoboard.
# No dia a dia quem liga e desliga o detector e o botao (botao.py, que abre
# junto com o Raspberry); este script e para testar e configurar.
#   ./rodar_pi.sh                      roda o detector (com a janela, se tiver tela)
#   ./rodar_pi.sh configurar-lampada   pega a chave da lampada Wi-Fi (so uma vez)
#   ./rodar_pi.sh testar-lampada       pisca a lampada 3 vezes
#   ./rodar_pi.sh testar-led           pisca o LED 5 vezes, para conferir a ligacao
#   ./rodar_pi.sh testar-botao         mostra cada aperto do botao na tela
#   ./rodar_pi.sh ver-log              acompanha o botao e o detector ligado por ele
# Outro pino no LED: LED_GPIO=27 ./rodar_pi.sh
# Outra lampada da conta: LAMPADA="Nome no app" ./rodar_pi.sh
set -e
cd "$(dirname "$0")"
PROJETO="$(pwd)"
CONFIG="$HOME/.config/lcf-visao"
SERVICO=lcf-visao-botao

if [ ! -x .venv/bin/python ]; then
    echo "Ambiente virtual nao encontrado. Rode antes o instalar_pi.sh."
    exit 1
fi

# Logo depois do instalar_pi.sh o usuario ja esta no grupo gpio, mas a sessao
# aberta ainda nao sabe disso. O sg roda com o grupo sem precisar reiniciar.
if ! id -nG | grep -qw gpio && getent group gpio | cut -d: -f4 | tr ',' '\n' | grep -qx "$(id -un)"; then
    exec sg gpio -c "$(printf '%q ' "$0" "$@")"
fi

case "${1:-}" in
    configurar-lampada)
        # O wizard grava as chaves na pasta atual: fica fora do projeto, so para este usuario
        mkdir -p "$CONFIG"
        chmod 700 "$CONFIG"
        cd "$CONFIG"
        echo "Responda Y (sim) para todas as perguntas do final, principalmente 'Poll local devices?'."
        echo
        "$PROJETO/.venv/bin/python" -m tinytuya wizard
        echo
        echo "Configuracao salva em $CONFIG. Teste com: $PROJETO/rodar_pi.sh testar-lampada"
        ;;
    testar-lampada)
        exec .venv/bin/python lampada.py
        ;;
    testar-led)
        exec .venv/bin/python led.py
        ;;
    testar-botao)
        # O servico do botao segura o pino: fica parado durante o teste e volta no fim
        if systemctl is-active --quiet "$SERVICO" 2>/dev/null; then
            echo "Parando o servico do botao durante o teste (pode pedir sua senha)..."
            sudo systemctl stop "$SERVICO"
            trap 'echo "Ligando o servico do botao de novo..."; sudo systemctl start "$SERVICO"' EXIT
        fi
        .venv/bin/python botao.py --testar ${2:+"$2"}
        ;;
    ver-log)
        echo "Log do botao e do detector (Ctrl+C para sair):"
        if id -nG | grep -qwE "adm|systemd-journal"; then
            exec journalctl -u "$SERVICO" -n 40 -f
        else
            exec sudo journalctl -u "$SERVICO" -n 40 -f
        fi
        ;;
    *)
        # Dois detectores nao conseguem usar a camera ao mesmo tempo
        if pgrep -f olho_aberto_fechado.py >/dev/null; then
            echo "O detector ja esta rodando (ligado pelo botao)."
            echo "Aperte o botao para desligar ele e rode este comando de novo."
            exit 1
        fi
        exec .venv/bin/python olho_aberto_fechado.py csi
        ;;
esac
