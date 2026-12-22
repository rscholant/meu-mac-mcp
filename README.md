<div align="center">

![Meu Mac MCP — seu assistente conectado ao Mac](docs/images/meu-mac-banner.svg)

**Conecte seu assistente de IA aos apps do Mac, com você no controle.**

[Baixar versões](https://github.com/rscholant/meu-mac-mcp/releases) · [Como instalar](#instalação) · [Recursos](#recursos) · [Código e licenças](#créditos)

</div>

## O que é?

Meu Mac MCP é um app de barra de menus para macOS. Ele conecta clientes MCP aos apps Apple e ao Computer Use em uma única aplicação. Você escolhe quais integrações cada cliente pode acessar e pode revogar a conexão a qualquer momento.

## Recursos

| Área | O que permite |
|---|---|
| Calendário e Lembretes | Consultar agenda, encontrar horários e gerenciar eventos e lembretes |
| Mail e Mensagens | Buscar conversas e emails, preparar respostas e enviar quando autorizado |
| Notas e Contatos | Buscar e gerenciar conteúdo conforme o acesso concedido |
| iCloud Drive | Acessar as pastas escolhidas por você |
| Computer Use | Interagir com janelas e a interface do Mac com permissões do sistema |
| Mapas, Clima, Localização e Atalhos | Consultar informações e executar atalhos autorizados |

As integrações começam desligadas para novos clientes. Algumas ações exigem acesso completo e permissões adicionais do macOS.

## Instalação

Requer macOS 14 ou posterior.

1. Abra [Releases](https://github.com/rscholant/meu-mac-mcp/releases) e escolha a versão mais recente.
2. Baixe o `.dmg` para seu Mac: `arm64` para Apple Silicon ou `x86_64` para Intel.
3. Abra o disco e arraste **Meu Mac MCP** para **Applications**.
4. Abra o app pela pasta Applications. Ele aparece na barra de menus.

> Os pacotes automáticos são prévias com assinatura ad hoc e sem notarização Apple. O macOS pode exibir um aviso do Gatekeeper. Confira a origem e o arquivo `.sha256` antes de abrir. A disponibilidade dos downloads depende da visibilidade do repositório.

## Primeira conexão

1. Abra **Settings → Permissions** e conceda os acessos do macOS necessários. Para Computer Use, siga também as instruções de Acessibilidade e Gravação de Tela.
2. Para **Codex**, abra **Clients → Configure local gateway** e reinicie o Codex.
3. Para **ChatGPT online**, configure o acesso remoto em **Server**, habilite o endereço HTTPS via Tailscale Funnel e use o endpoint `/mcp` no conector. Aprove o código correspondente no app e escolha as integrações.
4. Em **Clients**, revise os acessos de cada cliente e revogue conexões quando necessário.

O endereço público expõe o servidor à internet. Mantenha OAuth habilitado e conceda somente os acessos necessários. Veja [acesso remoto](docs/remote-access.md) e [OAuth](docs/oauth.md).

## Desenvolvimento

Para compilar localmente, instale Xcode Command Line Tools, Go conforme `go.mod` e [uv](https://docs.astral.sh/uv/). Na raiz:

```sh
(cd modules/mac-cua && uv sync --locked)
sh Scripts/build-development-app.sh --install
open "$HOME/Applications/Meu Mac MCP.app"
```

Cada push na `main` gera uma prévia para Apple Silicon e Intel em GitHub Actions. O workflow publica os discos e seus checksums em uma release de prévia. Builds de distribuição com Developer ID e notarização exigem credenciais Apple próprias.

## Documentação

- [Matriz de capacidades](MATRIZ-CAPACIDADES.md)
- [Plano do projeto](PLANO-MEU-MAC-MCP.md)
- [Clientes MCP](docs/clients.md)
- [Permissões e privacidade](docs/permissions-and-privacy.md)
- [Solução de problemas](docs/troubleshooting.md)

## Créditos

Construído sobre [Footbridge](https://github.com/mrahmadt/footbridge) e [mac-cua](https://github.com/hyprcat/mac-cua), sob Apache 2.0. Consulte [LICENSE](LICENSE), [NOTICE](NOTICE) e [licenças de terceiros](THIRD_PARTY_LICENSES.md).
