# Xtream Player para TV (LG webOS e Samsung Tizen)

Um único app web (`src/`) usado pelas duas marcas. O usuário informa o servidor,
o usuário e a senha da própria lista Xtream Codes; o app não fornece conteúdo.

O GitHub Actions ("Gerar apps de TV") gera o artefato `xtream-player-tv` com:

- `br.com.tropicotelecom.xtreamplayerfree_1.0.0_all.ipk`: app da **LG**
- `XtreamPlayer-tizen-projeto.zip`: projeto da **Samsung**, para assinar no Tizen Studio
- `XtreamPlayer-tizen-sem-assinatura.wgt`: pacote sem assinatura (referência)

## LG (webOS)
1. Na TV, instale o app **Developer Mode** (LG Content Store), entre com uma conta
   LG Developer, ligue o *Dev Mode Status* e o *Key Server*. A TV reinicia.
2. No PC: `npm install -g @webos-tools/cli`
3. `ares-setup-device` → adicione a TV (IP mostrado no app Developer Mode, porta 9922).
4. `ares-novacom --device tv --getkey` (use a *passphrase* mostrada na TV).
5. `ares-install --device tv br.com.tropicotelecom.xtreamplayerfree_1.0.0_all.ipk`

O modo desenvolvedor da LG expira em 50 h; renove pelo botão *Extend* no app Developer Mode.

## Samsung (Tizen)
A Samsung só aceita apps assinados com um certificado gerado para a sua TV.
1. Instale o **Tizen Studio** com *Samsung TV Extensions* e *Samsung Certificate Extension*.
2. Na TV: Apps → digite `12345` → ligue *Developer mode* e coloque o IP do PC. Reinicie a TV.
3. No Tizen Studio: *Device Manager* → conecte a TV pelo IP.
4. *Certificate Manager* → crie um certificado **Samsung** (login na conta Samsung;
   a TV conectada entra automaticamente no certificado).
5. Descompacte `XtreamPlayer-tizen-projeto.zip`, importe a pasta `tizen` como projeto web
   e use *Run As → Tizen Web Application*. Pela linha de comando:
   `tizen package -t wgt -s <perfil> -- tizen` e `tizen install -n XtreamPlayer.wgt -t <tv>`.
