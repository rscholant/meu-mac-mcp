# Meu Mac MCP

Servidor MCP pessoal e local, com uma única entrada para ferramentas de apps Apple e controle do computador.

Plano de desenvolvimento: [PLANO-MEU-MAC-MCP.md](PLANO-MEU-MAC-MCP.md).

Cobertura das operações: [MATRIZ-CAPACIDADES.md](MATRIZ-CAPACIDADES.md).

## Como é composto

- `gateway.py` conecta ao Footbridge por OAuth local e apresenta os dois backends ao cliente MCP por stdio.
- O backend Footbridge oferece ferramentas para Calendário, Lembretes, Mail, Mensagens, Notas, Contatos, Atalhos, iCloud Drive, Mapas, Localização e Clima. A revisão usada aqui disponibiliza 75 ferramentas.
- O backend `mac-cua` oferece 9 ferramentas de Computer Use, com acessibilidade, capturas de tela e eventos direcionados ao processo da janela.
- Os nomes aparecem com prefixos para indicar o backend: `apps__...` e `computer__...`.

Isso combina projetos públicos sob Apache-2.0; não usa o servidor, binário ou código proprietário do Macuse. Os arquivos `LICENSE` e `NOTICE` do Footbridge foram mantidos. Os avisos e licença de `modules/mac-cua` também foram mantidos.

## Preparar no Mac

Este checkout contém o código-fonte e o `uv.lock`. O app nativo e o ambiente Python são gerados localmente pelos comandos abaixo. Execute os comandos a partir da raiz do projeto.

1. Compile e instale o app do Footbridge em `~/Applications/Footbridge.app`, para conceder permissões à cópia que ficará no Mac:

   ```sh
   FOOTBRIDGE_SIGN_IDENTITY=- sh Scripts/build-development-app.sh --install
   ```

   O gateway descobre o endpoint local do app aberto pelo arquivo de runtime do Footbridge.

2. Prepare o backend de Computer Use:

   ```sh
   (cd modules/mac-cua && uv sync --locked)
   ```

3. Abra `~/Applications/Footbridge.app` e execute o login OAuth. Na janela do Footbridge, confira o código exibido no navegador e aprove as integrações desejadas.

   ```sh
   modules/mac-cua/.venv/bin/python footbridge_oauth.py
   ```

   Os tokens ficam em `~/Library/Application Support/Meu Mac MCP/oauth.json`, com acesso restrito ao usuário. O gateway renova o token automaticamente. Repita o login se revogar a conexão ou mudar o endpoint.

4. Instale o auxiliar permanente do Computer Use.

   ```sh
   sh Scripts/build-computer-app.sh --install
   ```

   No macOS 27.3, abra Privacidade e Segurança → System & App Protection Override. Adicione `~/Applications/Meu Mac MCP Computer.app` e escolha os apps que ele pode controlar. Para começar, selecione Finder e Perguntar Primeiro. Autorize Gravação de Tela se o macOS solicitar.

   Recompile o auxiliar se atualizar o Python do ambiente `uv`. A assinatura local pode mudar e o macOS pode pedir autorização novamente.

5. Copie `codex-mcp.example.toml` para a configuração do Codex e ajuste os caminhos se o checkout estiver em outro lugar.

## Configurar outro cliente MCP

Inicie `gateway.py` usando `modules/mac-cua/.venv/bin/python`. O transporte é stdio. Para clientes antigos, `FOOTBRIDGE_API_KEY` no ambiente ainda seleciona o acesso por chave. O exemplo do Codex está em `codex-mcp.example.toml`.

## Limites desta primeira versão

- A aprovação das integrações OAuth acontece na interface do Footbridge.
- Este build local usa assinatura ad hoc porque não há identidade Apple Development instalada. A cópia instalada tem caminho fixo; uma recompilação pode trocar a assinatura e fazer o macOS pedir permissões novamente.
- A ponte enumera as ferramentas quando inicia. Reinicie o servidor depois de mudar os acessos no Footbridge.
- A ponte não encaminha `_meta` de ferramentas do Footbridge, usado por algumas interfaces para cartões e recursos interativos. Esquemas e resultados MCP portáveis são encaminhados.
- Computer Use fica em um backend separado e não reproduz toda a lista de ações do Macuse. Nesta base são 9 ferramentas `mac-cua`.
- Os tokens OAuth são armazenados em arquivo privado local. Quem tiver acesso à conta macOS poderá usá-los. O Footbridge permite encerrar a conexão em Clients.
- Acesso a dados e ações depende das permissões que você conceder no Footbridge e no macOS. Mapas envia consultas ao serviço da Apple.

## Fontes e licenças

- [Footbridge — Apache-2.0](https://github.com/mrahmadt/footbridge)
- [mac-cua — Apache-2.0](https://github.com/hyprcat/mac-cua)
