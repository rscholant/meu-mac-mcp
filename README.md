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

1. Prepare o ambiente Python:

   ```sh
   (cd modules/mac-cua && uv sync --locked)
   ```

2. Compile e instale o app na barra de menus:

   ```sh
   sh Scripts/build-development-app.sh --install
   ```

   A instalação usa `~/Applications/Meu Mac MCP.app`. O script encerra a cópia anterior do projeto e guarda uma cópia da instalação anterior em `~/Library/Application Support/Meu Mac MCP/Backups` quando ela existe. Abra o app instalado.

3. Execute o login OAuth. Confira o código exibido no navegador e aprove as integrações desejadas na janela do app.

   ```sh
   modules/mac-cua/.venv/bin/python footbridge_oauth.py
   ```

   Os tokens ficam no Keychain do macOS. O gateway renova o token automaticamente e migra o arquivo privado antigo após confirmar a gravação. Repita o login se revogar a conexão ou mudar o endpoint.

4. Instale o auxiliar permanente do Computer Use.

   ```sh
   sh Scripts/build-computer-app.sh --install
   ```

   Em Settings → Permissions → Computer Use, use **Request helper screen access** para solicitar gravação de tela ao auxiliar. O macOS pode pedir que você encerre e reabra o app. No macOS 27.3, abra também Privacidade e Segurança → System & App Protection Override. Adicione `~/Applications/Meu Mac MCP Computer.app` e escolha os apps que ele pode controlar. Para começar, selecione Finder e Perguntar Primeiro.

   O build de desenvolvimento instala o auxiliar com a mesma identidade de assinatura do app. Recompile se atualizar o Python do ambiente `uv`. Trocar a identidade pode exigir nova autorização. Computer Use não captura áudio do sistema.

5. Em Settings → Clients → Codex, escolha **Configure local gateway**. O app preserva as outras entradas e cria um backup da configuração. Reinicie o Codex para carregar o servidor.

Para verificar as leituras disponíveis sem imprimir dados pessoais:

```sh
modules/mac-cua/.venv/bin/python Scripts/check-capabilities.py
```

O comando retorna código 2 quando alguma leitura está indisponível. Habilite apenas as integrações desejadas no cliente OAuth e conceda os acessos solicitados pelo macOS. Reinicie o Codex após mudar os acessos.

## Configurar outro cliente MCP

Inicie `gateway.py` usando `modules/mac-cua/.venv/bin/python`. O transporte é stdio. Para clientes antigos, `FOOTBRIDGE_API_KEY` no ambiente ainda seleciona o acesso por chave. O exemplo do Codex está em `codex-mcp.example.toml`.

## Limites desta primeira versão

- A aprovação das integrações OAuth acontece na interface do Meu Mac MCP.
- O build usa uma identidade Apple Development disponível no Keychain ou assinatura ad hoc como alternativa. O macOS pode solicitar permissões novamente se a assinatura mudar.
- A ponte enumera as ferramentas quando inicia. Reinicie o servidor depois de mudar os acessos no Footbridge.
- A ponte não encaminha `_meta` de ferramentas do Footbridge, usado por algumas interfaces para cartões e recursos interativos. Esquemas e resultados MCP portáveis são encaminhados.
- Computer Use fica em um backend separado e não reproduz toda a lista de ações do Macuse. Nesta base são 9 ferramentas `mac-cua`.
- Os tokens OAuth são armazenados no Keychain. A conexão pode ser encerrada em Clients.
- A instalação pessoal depende deste checkout e do ambiente Python local.
- Acesso a dados e ações depende das permissões que você conceder no Footbridge e no macOS. Mapas envia consultas ao serviço da Apple.

## Fontes e licenças

- [Footbridge — Apache-2.0](https://github.com/mrahmadt/footbridge)
- [mac-cua — Apache-2.0](https://github.com/hyprcat/mac-cua)
