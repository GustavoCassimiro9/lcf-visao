# lcf-visao

Detecta pela câmera se os olhos estão abertos ou fechados (MediaPipe) e controla uma luz no Raspberry Pi:

- **acende** depois de **5 s seguidos** de olhos abertos;
- **apaga** depois de **10 s seguidos** de olhos fechados (ou sem ninguém na frente da câmera);
- piscar não atrapalha: interrupções de até 1 s não zeram a contagem.

A luz é uma **lâmpada Wi-Fi Tramontina Smart** (plataforma Tuya), controlada pela rede local. Se a lâmpada não estiver configurada, o projeto usa um **LED na protoboard** no lugar.

Um **botão** ligado ao Raspberry liga e desliga a detecção: apertou, começa; apertou de novo, para e apaga a luz.

## O que precisa

- Raspberry Pi 3 (ou mais novo) com **Raspberry Pi OS 64 bits**, ligado na internet
- Câmera conectada no conector de câmera (CSI) do Raspberry
- Lâmpada Tramontina Smart na **mesma rede Wi-Fi** do Raspberry (a lâmpada só funciona em 2,4 GHz)
- Celular com o app **Smart Life** (Android ou iPhone)
- 1 botão de pressão (push button) e 2 jumpers fêmea-macho

## 1. Instalar no Raspberry

No terminal do Raspberry:

```bash
curl -fsSL https://raw.githubusercontent.com/GustavoCassimiro9/lcf-visao/main/instalar_pi.sh | bash
```

Demora alguns minutos e pode pedir a senha do Raspberry. O script:

1. apaga qualquer instalação anterior (a configuração da lâmpada é mantida);
2. instala os pacotes do sistema e o Python 3.12 com as bibliotecas;
3. libera o acesso ao GPIO (para o LED e o botão);
4. se a lâmpada já estiver configurada, pisca ela para testar; se não, mostra como ligar o LED;
5. mostra como ligar o botão, testa e deixa ele funcionando sempre que o Raspberry ligar.

Pode rodar de novo sempre que quiser atualizar: cada vez instala do zero.

## 2. Configurar a lâmpada (só na primeira vez)

### 2.1 Parear a lâmpada no app Smart Life

1. Se a lâmpada estiver no app **T smart** da Tramontina, remova ela de lá.
2. Coloque a lâmpada no modo de pareamento: ligue o interruptor e espere ela **piscar rápido (duas vezes por segundo)**. Se não piscar, desligue e ligue o interruptor 3 vezes seguidas.
3. No app **Smart Life**, adicione o dispositivo ("+" → Adicionar dispositivo) e siga o app.

Se o Smart Life reconhecer e controlar a lâmpada, está tudo certo para o resto.

### 2.2 Criar a conta de desenvolvedor da Tuya (grátis)

Ela só serve para pegar a chave da lâmpada; depois o controle é direto pela rede de casa. Os nomes no site podem mudar um pouco.

1. Crie uma conta em **https://platform.tuya.com**.
2. Vá em **Cloud → Development → Create Cloud Project** e preencha:
   - Industry e Development Method: **Smart Home**
   - Data Center: **Western America Data Center** (o do Brasil)
   - Na tela seguinte (serviços da API), só confirme.
3. Dentro do projeto, aba **Devices → Link App Account → Add App Account**: vai aparecer um QR code. No Smart Life, abra a aba **Eu** e toque no ícone de leitor no canto de cima para ler o QR code. Confirme no celular. A lâmpada deve aparecer na lista de dispositivos do projeto.
4. Na aba **Overview** do projeto, anote o **Access ID** e o **Access Secret**.

### 2.3 Pegar a chave da lâmpada no Raspberry

```bash
~/lcf-visao/rodar_pi.sh configurar-lampada
```

Abre um assistente em inglês. Responda assim:

| Pergunta | O que quer dizer | Resposta |
|---|---|---|
| `Use existing credentials (Y/n)` | Usar os dados digitados antes? (só aparece da 2ª vez) | `Y` se estavam certos |
| `Enter API Key from tuya.com` | Chave da API | o **Access ID** |
| `Enter API Secret from tuya.com` | Segredo da API | o **Access Secret** |
| `Enter any Device ID ... or 'scan'` | ID de um aparelho, ou procurar na rede | `scan` |
| `Enter Your Region` | Região da conta | `us` |
| `Download DP Name mappings? (Y/n)` | Baixar os nomes das funções? | `Y` |
| `Poll local devices? (Y/n)` | Procurar os aparelhos na rede agora? | `Y` (importante: acha o IP da lâmpada) |

A configuração fica em `~/.config/lcf-visao/`, só para esse usuário do Raspberry. **Não compartilhe esses arquivos nem o Access Secret**: eles dão controle da conta.

### 2.4 Testar

```bash
~/lcf-visao/rodar_pi.sh testar-lampada
```

A lâmpada deve piscar 3 vezes.

## 3. Ligar o botão

```
pino 13 (GPIO27) --jumper--> botão --jumper--> pino 14 (GND)
```

Não precisa de resistor (o Raspberry tem um interno). O pino 13 é o 7º da fileira de dentro (a dos ímpares) e o pino 14 fica do lado dele, na fileira da beirada. Se o botão tiver 4 perninhas, use duas em diagonal.

Teste com `~/lcf-visao/rodar_pi.sh testar-botao`: cada aperto aparece na tela como `Apertou` e `Soltou`.

## 4. Usar

- **Aperte o botão** para ligar o detector. Ele leva alguns segundos para abrir a câmera; depois a luz acende com 5 s de olhos abertos.
- **Aperte de novo** para desligar: a luz apaga e a câmera é liberada.
- O botão funciona assim que o Raspberry liga, sem teclado, tela ou SSH. Ligado pelo botão, o detector roda **sem a janela da câmera**.
- Para ver o que está acontecendo (apertos, estado dos olhos, luz): `~/lcf-visao/rodar_pi.sh ver-log`.

**O interruptor da lâmpada precisa ficar sempre ligado**: desligado, ela fica sem energia e não recebe comando.

Para testar sem o botão e **com a janela da câmera**, rode `~/lcf-visao/rodar_pi.sh` na área de trabalho do Raspberry (saia com `q` ou `Esc`; por SSH roda sem janela, saia com `Ctrl+C`). Antes, desligue o detector no botão: os dois não conseguem usar a câmera ao mesmo tempo.

| Comando | O que faz |
|---|---|
| `~/lcf-visao/rodar_pi.sh ver-log` | acompanha o botão e o detector |
| `~/lcf-visao/rodar_pi.sh testar-botao` | mostra cada aperto do botão |
| `~/lcf-visao/rodar_pi.sh configurar-lampada` | pega a chave da lâmpada (passo 2.3) |
| `~/lcf-visao/rodar_pi.sh testar-lampada` | pisca a lâmpada 3 vezes |
| `~/lcf-visao/rodar_pi.sh testar-led` | pisca o LED 5 vezes |
| `~/lcf-visao/rodar_pi.sh` | roda o detector sem o botão, com a janela |

## Ajustes

- **Tempos**: no começo de `led.py`, `ATRASO_LIGAR = 5.0`, `ATRASO_DESLIGAR = 10.0` e `TOLERANCIA = 1.0` (segundos).
- **Mais de uma lâmpada na conta**: escolha pelo nome do app, `LAMPADA="Nome no app" ~/lcf-visao/rodar_pi.sh`.
- **Sensibilidade do olho**: `LIMIAR_EAR` em `olho_aberto_fechado.py`. O valor `EAR` aparece na janela: olho aberto fica em torno de 0,25 a 0,35.
- **Outro pino para o botão**: reinstale passando o GPIO, por exemplo `curl -fsSL https://raw.githubusercontent.com/GustavoCassimiro9/lcf-visao/main/instalar_pi.sh | BOTAO_GPIO=22 bash`.

## Usar um LED em vez da lâmpada

O LED só é usado quando a lâmpada **não** está configurada (para voltar ao LED, apague a pasta `~/.config/lcf-visao`).

Material: 1 LED, 1 resistor de 220 a 330 Ω e 2 jumpers fêmea-macho (ponta fêmea no pino do Raspberry).

```
pino 11 (GPIO17) --jumper--> resistor --> perna LONGA do LED (+)
pino 9  (GND)    --jumper--------------> perna CURTA do LED (-)
```

O pino 1 fica na ponta da barra de pinos oposta às portas USB. Os pinos ímpares ficam na fileira de dentro: o pino 9 é o 5º e o pino 11 é o 6º dessa fileira. Não encoste nos pinos 2 e 4 (5V). Teste com `~/lcf-visao/rodar_pi.sh testar-led`. Para usar outro pino: `LED_GPIO=27 ~/lcf-visao/rodar_pi.sh`.

## Problemas comuns

| Mensagem ou sintoma | O que fazer |
|---|---|
| `Nenhuma lampada configurada` | Faça o passo 2.3 (`configurar-lampada`). |
| `Lampada: nao consegui acender (...)` | Confira se o interruptor está ligado e se a lâmpada e o Raspberry estão no mesmo Wi-Fi. O programa continua tentando sozinho. |
| `nao achei a lampada nesta rede Wi-Fi` | A lâmpada não está no mesmo Wi-Fi do Raspberry. Abra o Smart Life: se ela aparece offline, faça a linha abaixo. |
| Trocou de rede Wi-Fi (outro roteador, outra senha, outro lugar) | A lâmpada não muda de rede sozinha. Remova ela do Smart Life e pareie de novo já na rede nova (passo 2.1). Depois, com o Raspberry nessa mesma rede, rode `configurar-lampada` de novo (responda `Y` para os dados existentes) e `testar-lampada`. |
| `configurar-lampada` termina com `0 device IP addresses found` | O Raspberry e a lâmpada não estão na mesma rede, ou a rede bloqueia a comunicação entre aparelhos (comum em Wi-Fi de faculdade, empresa ou visitante). Use o roteador de casa ou o roteador do celular em 2,4 GHz. |
| O assistente não acha nenhum dispositivo | O QR code do passo 2.2 não foi lido, ou o Data Center do projeto é diferente do da conta do Smart Life. |
| A lâmpada foi pareada de novo no app | A chave muda: rode `configurar-lampada` de novo. |
| A luz troca demais ou de menos | Ajuste `LIMIAR_EAR` (veja Ajustes). |
| O LED não acende no `testar-led` | Confira a perna longa do lado do resistor, os pinos 9 e 11 e o resistor. |
| Aperto o botão e nada acontece | Rode `testar-botao`: se não aparecer `Apertou`, confira os jumpers nos pinos 13 e 14. Se aparecer, veja o `ver-log`. |
| `O detector ja esta rodando (ligado pelo botao)` | Aperte o botão para desligar o detector antes de rodar o `rodar_pi.sh`. |
