# Xtream Player para LG (webOS)

Versão web do app, feita para TVs LG com webOS 5 ou mais novo.
Mesmas funções da versão Android: login, categorias, canais, player e
programa atual / a seguir. Os dados da conta ficam salvos na TV.

## Controle remoto

| Tela | Teclas |
|---|---|
| Login | ↑/↓ muda de campo · OK abre o teclado · OK em "Entrar" conecta |
| Canais | ↑/↓ navega · OK abre categoria/canal · ◀/▶ troca de coluna · CH+/CH- pula página · Voltar sai |
| Player | ↑/↓ ou CH+/CH- troca de canal · OK mostra/oculta informações · Voltar volta à lista |

## Instalar na TV (modo desenvolvedor)

1. Crie uma conta em webostv.developer.lge.com.
2. Na TV, instale o app **Developer Mode** pela LG Content Store, abra,
   entre com a conta e ligue **Dev Mode Status** e **Key Server**. A TV reinicia.
   O modo desenvolvedor vale por 50 horas; renove no próprio app.
3. No PC, instale o Node.js e depois as ferramentas da LG:
   `npm install -g @webos-tools/cli`
4. Cadastre a TV (use o IP mostrado no app Developer Mode, porta 9922, usuário prisoner):
   `ares-setup-device`
   e baixe a chave com a "Passphrase" mostrada na TV:
   `ares-novacom --device tv --getkey`
5. Instale e abra:
   `ares-install --device tv com.exemplo.xtreamplayer_1.0.0_all.ipk`
   `ares-launch --device tv com.exemplo.xtreamplayer`

## Gerar o .ipk de novo (após mudar o código)

`ares-package webos_app`
