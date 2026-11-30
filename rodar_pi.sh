#!/usr/bin/env bash
# Roda o detector com a camera CSI do Raspberry Pi. A luz acende depois de 5 s
# com os olhos abertos e apaga depois de 10 s com os olhos fechados. A luz e a
# lampada Wi-Fi, se estiver configurada, ou o LED da protoboard.
#   ./rodar_pi.sh                      roda o detector
#   ./rodar_pi.sh configurar-lampada   pega a chave da lampada Wi-Fi (so uma vez)
#   ./rodar_pi.sh testar-lampada       pisca a lampada 3 vezes
#   ./rodar_pi.sh testar-led           pisca o LED 5 vezes, para conferir a ligacao
# Outro pino no LED: LED_GPIO=27 ./rodar_pi.sh
# Outra lampada da conta: LAMPADA="Nome no app" ./rodar_pi.sh
set -e
cd "$(dirname "$0")"
PROJETO="$(pwd)"
CONFIG="$HOME/.config/lcf-visao"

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
    *)
        exec .venv/bin/python olho_aberto_fechado.py csi
        ;;
esac
