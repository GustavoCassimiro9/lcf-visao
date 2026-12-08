"""
Lampada Wi-Fi (Tramontina Smart, plataforma Tuya) no lugar do LED.

A lampada e controlada pela rede local com a tinytuya, sem passar pela nuvem.
Para isso precisa da "local key" dela, obtida uma vez com:
    ./rodar_pi.sh configurar-lampada
Isso guarda tudo em ~/.config/lcf-visao/, fora do projeto: o instalar_pi.sh
nao apaga e as chaves nunca vao para o GitHub.

Para conferir, rode este arquivo sozinho e a lampada pisca 3 vezes:
    ./rodar_pi.sh testar-lampada

Se a conta tiver mais de uma lampada, escolha pelo nome que aparece no app:
    LAMPADA="Lampada do quarto" ./rodar_pi.sh
"""
import json
import os
import threading
import time

PASTA_CONFIG = os.path.expanduser(os.environ.get("LCF_CONFIG", "~/.config/lcf-visao"))
ARQUIVO_DISPOSITIVOS = os.path.join(PASTA_CONFIG, "devices.json")  # criado pelo wizard
ARQUIVO_SNAPSHOT = os.path.join(PASTA_CONFIG, "snapshot.json")     # IPs achados na rede
CATEGORIA_LUZ = "dj"  # categoria das lampadas na Tuya


def _ler_json(caminho):
    try:
        with open(caminho) as arquivo:
            return json.load(arquivo)
    except (OSError, ValueError):
        return None


def escolher_dispositivo():
    """Le os arquivos do wizard e devolve os dados da lampada, ou None se nao configurada."""
    dispositivos = _ler_json(ARQUIVO_DISPOSITIVOS)
    if not dispositivos:
        return None

    nome = os.environ.get("LAMPADA")
    if nome:
        candidatos = [d for d in dispositivos if d.get("name", "").lower() == nome.lower()]
        if not candidatos:
            nomes = ", ".join(d.get("name", "?") for d in dispositivos)
            print(f"Lampada '{nome}' nao encontrada. Dispositivos da conta: {nomes}")
            return None
    else:
        candidatos = [d for d in dispositivos if d.get("category") == CATEGORIA_LUZ] or dispositivos
    escolhido = candidatos[0]

    # IP e versao do protocolo vem da busca na rede que o wizard faz no fim
    ip = versao = None
    for item in (_ler_json(ARQUIVO_SNAPSHOT) or {}).get("devices", []):
        if item.get("id") == escolhido.get("id"):
            ip, versao = item.get("ip") or None, item.get("version") or None
    if not (ip and versao):
        ip = versao = None  # a tinytuya procura os dois na rede sozinha

    return {"id": escolhido["id"], "key": escolhido.get("key", ""),
            "nome": escolhido.get("name", escolhido["id"]), "ip": ip, "versao": versao}


class Lampada:
    """Lampada Wi-Fi com a mesma interface do LED da gpiozero: on(), off() e close().

    Os comandos vao por uma thread separada: se a lampada demorar a responder
    ou sair da rede, a camera continua rodando sem travar. Se um comando falha,
    tenta de novo a cada poucos segundos ate conseguir.
    """

    TENTAR_DE_NOVO = 3.0  # segundos entre tentativas quando a lampada nao responde

    def __init__(self, dispositivo):
        self.nome = dispositivo["nome"]
        self._dispositivo = dispositivo
        self._d = None              # conexao com a lampada (aberta na thread)
        self._desejado = None       # ultimo estado pedido (True = acesa)
        self._enviado = None        # ultimo estado que a lampada confirmou
        self._acordar = threading.Event()
        self._fechando = False
        self._thread = threading.Thread(target=self._trabalhar, daemon=True)
        self._thread.start()

    def on(self):
        self._pedir(True)

    def off(self):
        self._pedir(False)

    def close(self, espera=5.0):
        """Espera o ultimo comando (normalmente apagar) chegar na lampada e encerra."""
        self._fechando = True
        self._acordar.set()
        self._thread.join(espera)

    def _pedir(self, acesa):
        self._desejado = acesa
        self._acordar.set()

    def _trabalhar(self):
        while True:
            alvo = self._desejado
            if alvo is None or alvo == self._enviado:
                if self._fechando:
                    return
                self._acordar.wait()
                self._acordar.clear()
            elif self._enviar(alvo):
                self._enviado = alvo
            elif self._fechando:
                return  # saindo do programa: nao fica insistindo
            else:
                # Tenta de novo daqui a pouco (ou antes, se pedirem outro estado)
                self._acordar.wait(self.TENTAR_DE_NOVO)
                self._acordar.clear()

    def _conectar(self):
        import tinytuya

        disp = self._dispositivo
        if not disp["ip"]:
            print(f"Procurando a lampada '{self.nome}' na rede...")
        try:
            d = tinytuya.BulbDevice(
                disp["id"], address=disp["ip"] or "Auto", local_key=disp["key"],
                version=disp["versao"], connection_timeout=3,
                connection_retry_limit=1, connection_retry_delay=1,
            )
        except RuntimeError:
            if disp["ip"]:
                raise
            # Erro da busca automatica: a lampada nao respondeu na rede
            raise RuntimeError("nao achei a lampada nesta rede Wi-Fi") from None
        print(f"Lampada '{self.nome}' em {d.address} (protocolo {d.version}).")
        return d

    def _enviar(self, acesa):
        try:
            if self._d is None:
                self._d = self._conectar()
            resposta = self._d.turn_on() if acesa else self._d.turn_off()
        except Exception as erro:  # lampada fora da rede, desligada no interruptor...
            resposta = {"Error": str(erro)}
        if isinstance(resposta, dict) and "Error" in resposta:
            acao = "acender" if acesa else "apagar"
            depois = "" if self._fechando else " Tentando de novo..."
            print(f"Lampada: nao consegui {acao} ({resposta['Error']}).{depois}")
            if self._d is not None:
                self._d.close()
            self._d = None  # reconecta na proxima tentativa
            # O IP salvo pelo wizard pode ter mudado (o roteador trocou o IP ou a
            # rede Wi-Fi e outra): daqui em diante procura a lampada na rede
            self._dispositivo["ip"] = self._dispositivo["versao"] = None
            return False
        return True


def criar_lampada():
    """Devolve a Lampada configurada, ou None se ela ainda nao foi configurada."""
    dispositivo = escolher_dispositivo()
    if dispositivo is None:
        return None
    try:
        import tinytuya  # noqa: F401  (so confere se esta instalada)
    except ImportError:
        print("Lampada configurada, mas a tinytuya nao esta instalada: usando o LED.")
        return None
    print(f"Usando a lampada Wi-Fi '{dispositivo['nome']}' no lugar do LED.")
    lampada = Lampada(dispositivo)
    lampada.off()  # comeca apagada, igual ao LED
    return lampada


def piscar(vezes=3):
    lampada = criar_lampada()
    if lampada is None:
        print(f"Nenhuma lampada configurada em {PASTA_CONFIG}.")
        print("Configure com: ./rodar_pi.sh configurar-lampada")
        raise SystemExit(1)
    for _ in range(vezes):
        print("Acendendo...")
        lampada.on()
        time.sleep(3)
        print("Apagando...")
        lampada.off()
        time.sleep(3)
    lampada.close()
    print("Se a lampada nao piscou, veja as mensagens acima e confira se o interruptor esta ligado.")


if __name__ == "__main__":
    piscar()
