# Xtream Player (Flutter)

Player IPTV para **celular e Android TV**, compatível com a API **Xtream Codes**
(`player_api.php`). Esta versão tem **TV ao vivo + guia de programação (EPG)**.

## O que o app faz

- Login com servidor, usuário e senha (a conta fica salva no aparelho)
- Categorias de canais ao vivo + "Todos os canais", com busca por nome
- Layout em dois painéis em telas largas (TV/tablet) e em lista no celular
- Guia de programação por canal (botão 📅 ou toque longo)
- Player em tela cheia com libmpv (media_kit): toca `.ts` e `.m3u8`
- Info do canal com programa atual, barra de progresso e "A seguir"
- Troca de canal: **↑/↓ ou CH+/CH-** no controle; **deslizar** no celular
- Navegação completa pelo controle remoto (D-pad + OK) e ícone na tela inicial da Android TV
- Tela "Minha conta": vencimento, conexões e formato do stream

## Como rodar

Pré-requisitos: [Flutter](https://docs.flutter.dev/get-started/install) 3.27 ou mais novo e Android SDK.

```bash
cd xtream_player
./configurar_android.sh        # Windows: configurar_android.bat
flutter run                    # com celular/TV conectado via USB ou ADB
```

O script cria a pasta `android/` com `flutter create` e copia o
`AndroidManifest.xml` (permissões, suporte a TV, HTTP liberado) e o banner da
Android TV que estão em `android_extra/`.

### Gerar o APK

```bash
flutter build apk --release --split-per-abi
```

Os APKs ficam em `build/app/outputs/flutter-apk/`. Para TV Box e a maioria dos
celulares use o `arm64-v8a`; TV Boxes mais antigas costumam usar `armeabi-v7a`.

### Instalar na Android TV

1. Na TV: Configurações → Preferências do dispositivo → Sobre → clique 7× em
   "Build" para ativar o modo desenvolvedor, depois ative a **Depuração USB/ADB**.
2. No computador: `adb connect IP_DA_TV` e `adb install app-arm64-v8a-release.apk`.

## TVs Samsung (Tizen)

O mesmo código roda em TVs Samsung de 2021 em diante. Só o player muda:
na Samsung é usado o player nativo da TV (AVPlay, pacote `video_player_avplay`),
no Android continua o media_kit. A escolha é feita no ponto de entrada:
`lib/main.dart` (Android) e `lib/main_tizen.dart` (Samsung).

Diferente do APK, o app da Samsung precisa ser assinado com um certificado
ligado à sua TV, então a compilação é feita no seu PC (Windows):

1. Instale o **Git** e o **Tizen Studio**. No Package Manager do Tizen Studio,
   instale as ferramentas da TV: "Samsung Certificate Extension" e "TV Extensions".
2. Instale o flutter-tizen (ele baixa o próprio Flutter):
   `git clone https://github.com/flutter-tizen/flutter-tizen.git C:\src\flutter-tizen`,
   adicione `C:\src\flutter-tizen\bin` ao PATH e rode `flutter-tizen doctor`.
3. Na TV: abra **Apps**, digite **12345** no controle, ligue o **Developer mode**,
   informe o IP do seu PC e reinicie a TV.
4. No PC: `sdb connect IP_DA_TV` (o `sdb` fica em `tizen-studio\tools`).
5. No Tizen Studio: **Tools → Certificate Manager → +** → Samsung → TV.
   Crie o certificado (pede login na conta Samsung) e deixe-o ativo.
6. Na pasta do projeto:
   ```
   configurar_samsung.bat 6.5
   cd tizen_app
   flutter-tizen run --release
   ```
   O número é a versão da TV: `6.0` para 2021, `6.5` para 2022 a 2025, `10.0` para 2026.

A pasta `tizen_app/` é gerada pelo script; não envie ela para o GitHub.

## Estrutura

```
lib/
  main.dart               entrada Android (player media_kit)
  main_tizen.dart         entrada Samsung (player AVPlay)
  app.dart                tema escuro, atalhos do controle remoto
  player/                 interface do player + uma implementação por plataforma
  models.dart             Account, LiveCategory, Channel, EpgEntry
  xtream_api.dart         cliente da API Xtream Codes
  storage.dart            salva a conta (shared_preferences)
  screens/
    login_screen.dart
    home_screen.dart      categorias + canais
    player_screen.dart    player em tela cheia + info/EPG
  widgets/
    channel_list.dart     lista de canais com busca
    epg_sheet.dart        guia de programação
android_extra/            manifest e banner para Android TV
tizen_extra/              pubspec e ajuste de manifest da Samsung
```

## Endpoints Xtream usados

| Função | URL |
|---|---|
| Login / info da conta | `/player_api.php?username=U&password=P` |
| Categorias ao vivo | `...&action=get_live_categories` |
| Canais | `...&action=get_live_streams[&category_id=ID]` |
| EPG resumido | `...&action=get_short_epg&stream_id=ID&limit=N` |
| Stream | `/live/U/P/STREAM_ID.ts` (ou `.m3u8`) |

O formato (`ts` ou `m3u8`) é escolhido automaticamente a partir de
`allowed_output_formats` da conta.

## Próximos passos sugeridos

- Filmes (VOD) e Séries: `get_vod_categories`, `get_vod_streams`,
  `get_series`, `get_series_info`; streams em `/movie/U/P/ID.ext` e `/series/U/P/ID.ext`
- Favoritos e histórico (shared_preferences ou sqflite)
- EPG completo em grade via `xmltv.php`
- Senha em `flutter_secure_storage` em vez de `shared_preferences`
- Múltiplas contas

## Observações

- `usesCleartextTraffic="true"` está ligado porque muitos servidores IPTV usam HTTP.
- Se algum servidor recusar a conexão, troque `kUserAgent` em `lib/xtream_api.dart`.
- O app é só o player: o conteúdo vem do provedor configurado pelo usuário.
  Use apenas com listas que você tem direito de acessar.
