# Meu Mac MCP

Servidor MCP pessoal e local, com uma única entrada para ferramentas de apps Apple e controle do computador.

Plano de desenvolvimento: [PLANO-MEU-MAC-MCP.md](PLANO-MEU-MAC-MCP.md).

## Como é composto

- `gateway.py` inicia os dois backends e apresenta as ferramentas ao cliente MCP por stdio.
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

   O gateway usa o binário local em `Native/.build/Footbridge.app/Contents/Helpers/footbridge-engine` para falar com o serviço aberto em `~/Applications/Footbridge.app`.

2. Prepare o backend de Computer Use:

   ```sh
   (cd modules/mac-cua && uv sync --locked)
   ```

3. Abra `~/Applications/Footbridge.app` e configure um cliente nas preferências do Footbridge. Deixe o app aberto para que o engine local esteja disponível. Crie uma chave para esse cliente e dê somente as permissões necessárias. A chave é passada ao processo pelo host MCP; a ponte não a grava em arquivo.

4. Autorize Acessibilidade e Gravação de Tela do macOS para `mac-cua` quando quiser usar `computer__...`.

5. Copie `codex-mcp.example.toml` para a configuração do Codex, ajuste os caminhos se o checkout estiver em outro lugar e substitua `COLE_A_CHAVE_DO_CLIENTE` pela chave criada no Footbridge. Não compartilhe essa chave.

## Configurar outro cliente MCP

Inicie `gateway.py` usando `modules/mac-cua/.venv/bin/python`. O transporte é stdio. O host precisa passar `FOOTBRIDGE_API_KEY` no ambiente. O exemplo do Codex está em `codex-mcp.example.toml`.

## Limites desta primeira versão

- A interface do Footbridge, a criação da chave e as concessões de acesso ainda são feitas manualmente.
- Este build local usa assinatura ad hoc porque não há identidade Apple Development instalada. A cópia instalada tem caminho fixo; uma recompilação pode trocar a assinatura e fazer o macOS pedir permissões novamente.
- A ponte enumera as ferramentas quando inicia. Reinicie o servidor depois de mudar os acessos no Footbridge.
- A ponte não encaminha `_meta` de ferramentas do Footbridge, usado por algumas interfaces para cartões e recursos interativos. Esquemas e resultados MCP portáveis são encaminhados.
- Computer Use fica em um backend separado e não reproduz toda a lista de ações do Macuse. Nesta base são 9 ferramentas `mac-cua`.
- A chave do Footbridge não é persistida pela ponte; porém o host MCP precisa recebê-la para iniciar o backend.
- Acesso a dados e ações depende das permissões que você conceder no Footbridge e no macOS. Mapas envia consultas ao serviço da Apple.

## Fontes e licenças

- [Footbridge — Apache-2.0](https://github.com/mrahmadt/footbridge)
- [mac-cua — Apache-2.0](https://github.com/hyprcat/mac-cua)
