"""
Botao que liga e desliga o detector de olhos, sem precisar de teclado.

Este programa fica sempre rodando: o instalar_pi.sh configura para ele abrir
junto com o Raspberry. Apertou o botao: abre o detector (sem a janela da
camera). Apertou de novo: fecha o detector, que apaga a luz e libera a camera.
O que acontece aparece no log:
    ./rodar_pi.sh ver-log

Material: 1 botao de pressao (push button) e 2 jumpers femea-macho. Nao precisa
de resistor: o Raspberry tem um resistor interno (pull-up) que segura o pino.

Ligacao (numeracao fisica dos pinos do Raspberry Pi):
    pino 13 (GPIO27) -> botao -> pino 14 (GND)
Se o botao tiver 4 perninhas, use duas em diagonal.

Para conferir a ligacao (mostra "Apertou" e "Soltou" na tela):
    ./rodar_pi.sh testar-botao
"""
import os
import signal
import subprocess
import sys
import time

# Numeracao BCM (a do "GPIO27"), nao a do pino fisico.
# Para usar outro pino: BOTAO_GPIO=22 (e reinstale, para o servico usar tambem)
PINO_BOTAO = int(os.environ.get("BOTAO_GPIO", "27"))

PASTA = os.path.dirname(os.path.abspath(__file__))
DETECTOR = [sys.executable, "-u", os.path.join(PASTA, "olho_aberto_fechado.py"), "csi"]

INTERVALO_MINIMO = 1.0  # apertos mais proximos que isso sao ignorados (s)
ESPERA_FECHAR = 15.0    # tempo para o detector apagar a luz e fechar sozinho (s)


def criar_botao():
    try:
        from gpiozero import Button
    except ImportError:
        print("gpiozero nao instalada: rode o instalar_pi.sh.")
        raise SystemExit(1)
    try:
        # pull_up: o pino fica em 1 e vai para 0 quando o botao liga ele ao GND.
        # bounce_time ignora o "tremido" do contato metalico ao apertar.
        return Button(PINO_BOTAO, pull_up=True, bounce_time=0.05)
    except Exception as erro:  # fora do Raspberry, sem permissao, pino ocupado...
        print(f"Nao foi possivel usar o botao no GPIO{PINO_BOTAO}: {erro}")
        raise SystemExit(1)


def ligar_detector():
    print("Botao: ligando o detector.")
    # Sessao propria: ao desligar da para encerrar de uma vez o detector e o
    # que ele abriu (o rpicam-vid da camera)
    return subprocess.Popen(DETECTOR, cwd=PASTA, start_new_session=True)


def desligar_detector(processo):
    print("Botao: desligando o detector.")
    # Mesmo efeito do Ctrl+C: o detector apaga a luz e libera a camera
    processo.send_signal(signal.SIGINT)
    try:
        processo.wait(ESPERA_FECHAR)
    except subprocess.TimeoutExpired:
        print("O detector nao fechou a tempo; forcando.")
        processo.kill()
        processo.wait()
    # Nada que o detector abriu fica para tras segurando a camera
    try:
        os.killpg(processo.pid, signal.SIGTERM)
    except (ProcessLookupError, PermissionError):
        pass
    print("Detector desligado.")


def rodar():
    """Fica esperando o botao: cada aperto liga ou desliga o detector."""
    botao = criar_botao()
    processo = None
    ultimo = -INTERVALO_MINIMO
    # Desligar o Raspberry (ou systemctl stop) manda SIGTERM: fecha o detector antes de sair
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    print(f"Esperando o botao no GPIO{PINO_BOTAO}...")
    try:
        while True:
            if processo is not None and processo.poll() is not None:
                print(f"O detector fechou sozinho (codigo {processo.returncode}). "
                      "Aperte o botao para ligar de novo.")
                processo = None
            if not botao.wait_for_press(timeout=1):
                continue
            agora = time.monotonic()
            if agora - ultimo >= INTERVALO_MINIMO:
                ultimo = agora
                if processo is None:
                    processo = ligar_detector()
                else:
                    desligar_detector(processo)
                    processo = None
            botao.wait_for_release()
    finally:
        if processo is not None and processo.poll() is None:
            desligar_detector(processo)
        botao.close()


def testar(segundos=None):
    """Mostra cada aperto na tela, para conferir a ligacao."""
    botao = criar_botao()
    apertos = []
    botao.when_pressed = lambda: (apertos.append(1), print("Apertou", flush=True))
    botao.when_released = lambda: print("Soltou", flush=True)
    if segundos:
        print(f"Aperte o botao algumas vezes nos proximos {segundos:g} segundos...")
    else:
        print("Aperte o botao algumas vezes (Ctrl+C para sair)...")
    try:
        if segundos:
            time.sleep(segundos)
        else:
            signal.pause()
    except KeyboardInterrupt:
        pass
    finally:
        botao.close()
    if apertos:
        print(f"{len(apertos)} aperto(s): o botao esta funcionando.")
    else:
        print(f"Nenhum aperto: confira os jumpers nos pinos 13 (GPIO{PINO_BOTAO}) e 14 (GND).")


def main():
    try:
        if len(sys.argv) > 1 and sys.argv[1] == "--testar":
            testar(float(sys.argv[2]) if len(sys.argv) > 2 else None)
        else:
            rodar()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
