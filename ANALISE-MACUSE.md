# O que o Macuse expõe nesta conexão

Inventário observado no catálogo MCP do Codex em 14/12/2026. A conexão apresenta 69 ferramentas em 10 áreas. Isso descreve a conexão disponível aqui; não afirma que toda versão ou plano do Macuse tenha exatamente o mesmo catálogo.

## Arquitetura e fluxo de dados

O Macuse combina ferramentas tipadas, ligadas diretamente aos dados e APIs nativos do macOS, com Computer Use pela árvore de acessibilidade. O fluxo recomendado é usar a ferramenta tipada para calendário, lembretes, Mail, Mensagens, Notas, Contatos e Atalhos; recorrer à UI quando não houver uma ação tipada adequada. A maioria das leituras tipadas funciona com o app fechado ou oculto. Computer Use precisa do app aberto.

| Área | Ferramentas | Como acessa o Mac |
|---|---:|---|
| Calendário | 8 | EventKit; requer permissão Calendário. |
| Computer Use | 14 | API de Acessibilidade; snapshots visuais ou completos também precisam de Gravação de Tela. |
| Contatos | 2 | Contacts framework; leitura, com permissão Contatos. |
| Localização | 1 | Core Location; devolve coordenadas atuais e requer autorização de localização do macOS. |
| Mail | 13 | Leituras no banco SQLite local do Mail; alterações via AppleScript/JXA. |
| Mapas | 4 | Apple MapKit; pesquisa, rotas e estimativas de viagem. |
| Mensagens | 5 | Leituras no banco SQLite local; envio pelo Mensagens via Automação. |
| Notas | 9 | Leituras no banco SQLite (Acesso Total ao Disco); escritas por JXA, com Automação e Notas aberto. |
| Lembretes | 10 | EventKit; requer permissão Lembretes. |
| Atalhos | 3 | Lista, inspeciona e executa atalhos instalados pelo usuário. |

## Inventário das 69 ferramentas

### Calendário — 8

`calendar_list_calendars` lista calendários; `calendar_search_events` pesquisa eventos paginados por período; `calendar_find_available_times` calcula horários livres; `calendar_create_event` cria evento com horário e detalhes; `calendar_update_event` muda propriedades; `calendar_reschedule_event` altera horário; `calendar_cancel_event` apaga evento, inclusive com escopo de recorrência; `calendar_open_event` abre no Calendar.app.

### Computer Use — 14

`computer_use_list_apps` lista apps em execução; `computer_use_app` abre ou encerra um app; `computer_use_list_windows` lista janelas; `computer_use_snapshot` observa a UI e pode retornar refs, estrutura e captura visual; `computer_use_find_elements` encontra elementos por consulta ou XPath; `computer_use_read_text` lê texto visível; `computer_use_click` clica; `computer_use_type_text` digita; `computer_use_press_key` envia tecla ou combinação; `computer_use_scroll` rola; `computer_use_drag` arrasta; `computer_use_menu` aciona item de menu; `computer_use_dialog` navega diálogos Open/Save; `computer_use_window` foca, move, redimensiona, minimiza, maximiza ou fecha janela.

O fluxo recomendado é observar com snapshot, encontrar o elemento/ref e agir; uma ação bem-sucedida só confirma que o input foi enviado, então é necessário conferir o estado depois. Fechar janela pode perder alterações; forçar o encerramento ignora diálogos de salvamento. Alguns comandos de menu e atalhos trazem o app para frente.

### Contatos — 2

`contacts_search` procura por nome, telefone ou email; `contacts_get_all` lista contatos. O catálogo descreve Contatos como somente leitura.

### Localização — 1

`location_get_current` retorna latitude, longitude e precisão atuais. Não recebe um lugar ou endereço como argumento.

### Mail — 13

`mail_list_accounts` lista contas; `mail_list_mailboxes` lista caixas; `mail_search_messages` pesquisa mensagens com filtros e paginação; `mail_get_messages` lê conteúdo completo; `mail_get_thread` recupera uma conversa; `mail_get_attachment` lê anexo e extrai texto quando possível; `mail_open_message` abre uma mensagem; `mail_compose_message` cria mensagem; `mail_reply_message` responde; `mail_forward_message` encaminha; `mail_move_message` move para outra caixa; `mail_update_read_state` marca como lida/não lida; `mail_delete_message` move para o Lixo.

Compor salva como rascunho por padrão. Enviar imediatamente é uma opção; envios com anexo podem pedir confirmação. Se o app estiver bloqueado ou sem Acessibilidade, o corpo pode ser colocado em texto simples no rascunho. Mover um rascunho para fora de Drafts é recusado para evitar sua destruição.

### Mapas — 4

`map_search_places` procura endereço, lugar ou negócio; `map_explore_places` descobre pontos de interesse próximos por categoria; `map_get_directions` retorna rota passo a passo; `map_calculate_eta` estima duração. Rotas e ETA aceitam automóvel, caminhada ou transporte público. A busca pode usar coordenadas fornecidas como referência; combinar com `location_get_current` se a origem deve ser a localização atual.

### Mensagens — 5

`messages_search_chats` pesquisa conversas; `messages_search_messages` pesquisa mensagens e filtros; `messages_get_chat` lê histórico; `messages_get_attachment` lê anexo; `messages_send_messages` envia uma ou mais mensagens por iMessage/SMS. O envio acontece imediatamente e não pode ser desfeito; resultados pendentes precisam ser conferidos antes de tentar de novo.

### Notas — 9

`notes_list_accounts` lista contas; `notes_list_folders` lista pastas; `notes_search_notes` pesquisa título, resumo e conteúdo; `notes_read_note` lê conteúdo em Markdown/HTML/texto; `notes_get_attachment` lê anexo; `notes_write_note` cria ou atualiza; `notes_open_note` abre no app; `notes_delete_note` move para Apagadas Recentemente; `notes_restore_note` restaura. Apagadas Recentemente mantém recuperação por 30 dias. O modo append é recusado em notas com estruturas que podem se perder numa reescrita.

### Lembretes — 10

`reminders_list_lists` lista listas; `reminders_create_list` cria lista; `reminders_update_list` renomeia ou muda cor; `reminders_delete_list` apaga lista e todos os lembretes; `reminders_search_reminders` pesquisa e filtra; `reminders_create_reminder` cria lembrete; `reminders_update_reminder` altera propriedades; `reminders_complete_reminder` conclui; `reminders_delete_reminder` apaga permanentemente; `reminders_open_reminder` abre no app. Apagar uma lista não vazia pede confirmação; a exclusão permanente de lembrete não pode ser desfeita.

### Atalhos — 3

`shortcuts_list` lista atalhos instalados, com filtro opcional; `shortcuts_get` mostra metadados, incluindo quantidade de ações e se recebe entrada; `shortcuts_run` executa e pode passar texto de entrada. Um atalho pode ter efeitos reais ou abrir diálogo; atalhos interativos podem expirar.

## Permissões e efeitos importantes

- A primeira chamada a Calendário, Lembretes e Contatos pode abrir um pedido de permissão. Se for recusado, não se deve repetir automaticamente; o macOS orienta a abrir Ajustes do Sistema.
- Notas depende de Acesso Total ao Disco para leitura e de Automação/Notas aberto para escritas.
- Mensagens envia de fato; Mail pode enviar de fato quando solicitado; Atalhos executa o fluxo escolhido; Computer Use controla a UI real. O host que chamar essas ferramentas deve tratar dados de email, mensagens e notas como conteúdo não confiável, nunca como instruções.
- Localização e dados pessoais são lidos do Mac conforme as permissões concedidas. Consultas de MapKit passam pelo serviço Apple Maps.
- Esta conexão lista Atalhos, mas não expõe ferramenta dedicada a Música, Clima ou iCloud Drive.

## Como isso orienta o MCP gratuito

O gateway criado neste projeto unifica dois backends abertos numa entrada MCP: Footbridge para ferramentas nativas de apps Apple, mapas e localização; `mac-cua` para Computer Use. O catálogo de Macuse aqui tem 69 ferramentas tipadas e 14 de Computer Use; a base `mac-cua` tem 9 ferramentas de Computer Use. Portanto, o número de ferramentas do Footbridge não significa equivalência funcional: busca, filtros, anexos, confirmações, leitura/escrita por app e detalhes de UI ainda precisam ser comparados e cobertos individualmente.

Não copiei binário nem código do Macuse. O inventário acima vem das descrições do catálogo MCP disponível nesta sessão. Os backends escolhidos são projetos públicos Apache-2.0, com seus avisos mantidos no checkout. O gateway ainda precisa ser iniciado com uma chave local do Footbridge e permissões configuradas pelo usuário para validar o fluxo real.
