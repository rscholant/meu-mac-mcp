# Matriz de capacidades

Comparação do inventário Macuse em [ANALISE-MACUSE.md](ANALISE-MACUSE.md) com os schemas e descrições do Meu Mac MCP e do mac-cua neste checkout. O estado indica cobertura no código. A execução no Mac ainda depende de permissões e validação por operação.

A listagem de calendários foi validada pelo gateway com Calendar Read Only após a autorização da instalação assinada. A observação do Finder retornou árvore e captura após a autorização do ChatGPT/Codex. Lembretes, Mail e Notas ainda precisam de autorização no cliente OAuth e no macOS.

## Calendário e Lembretes

| Operação | Meu Mac MCP | Estado | Entrada e saída | Permissão e efeitos |
|---|---|---|---|---|
| Listar calendários | `apps__calendar_list_calendars` | Completa | Sem parâmetros, lista IDs, contas, cores e edição | Calendar Read Only |
| Buscar eventos | `apps__calendar_search_events` | Completa | Período, texto e calendários, página de eventos e ocorrências | Calendar Read Only |
| Encontrar horários livres | `apps__calendar_find_available_times` | Completa | Período, duração e horário de trabalho, intervalos livres | Calendar Read Only; limite de 62 dias |
| Criar evento | `apps__calendar_create_event` | Completa | Título, horários e campos opcionais, evento criado | Full Access; pode criar recorrência |
| Atualizar ou reagendar | `apps__calendar_update_event`, `apps__calendar_reschedule_event` | Completa | ID, campos ou horários, evento atualizado | Full Access; recorrência exige escopo |
| Cancelar evento | `apps__calendar_cancel_event` | Completa | ID e escopo, resultado da exclusão | Full Access; exclusão permanente pode avisar participantes |
| Abrir evento | `apps__calendar_open_event` | Completa | ID e ocorrência, abertura no app | Full Access; altera a interface |
| Listar e buscar lembretes | `apps__reminders_list_lists`, `apps__reminders_search_reminders` | Completa | Lista, texto, status e datas, listas ou lembretes paginados | Reminders Read Only; busca começa pelos incompletos |
| Criar e editar lembrete | `apps__reminders_create_reminder`, `apps__reminders_update_reminder` | Completa | Título ou ID e campos, lembrete alterado | Full Access |
| Concluir ou reabrir | `apps__reminders_complete_reminder` | Completa | ID e estado, resultado da alteração | Full Access |
| Gerenciar listas | `apps__reminders_create_list`, `apps__reminders_update_list`, `apps__reminders_delete_list` | Completa | Nome ou ID, lista ou resultado | Full Access; excluir lista não vazia exige token de confirmação |
| Excluir ou abrir lembrete | `apps__reminders_delete_reminder`, `apps__reminders_open_reminder` | Completa | ID, resultado ou abertura no app | Full Access; exclusão permanente |

## Mail e Notas

| Operação | Meu Mac MCP | Estado | Entrada e saída | Permissão e efeitos |
|---|---|---|---|---|
| Listar contas e caixas | `apps__mail_list_accounts`, `apps__mail_list_mailboxes` | Completa | Conta opcional, contas ou caixas | Mail Read Only |
| Buscar e ler mensagens | `apps__mail_search_messages`, `apps__mail_get_messages`, `apps__mail_get_thread` | Completa | Filtros ou IDs, resumo, corpo ou conversa | Mail Read Only; até 10 corpos por chamada |
| Ler anexo | `apps__mail_get_attachment` | Parcial | ID da mensagem e do anexo, texto ou imagem | Mail Read Only; formatos e tamanhos limitados |
| Compor, responder e encaminhar | `apps__mail_compose_message`, `apps__mail_reply_message`, `apps__mail_forward_message` | Completa | Destinatários, corpo e ID quando aplicável, rascunho ou envio | Full Access; envio imediato exige opção explícita e entrega não é garantida |
| Mover, marcar ou excluir | `apps__mail_move_message`, `apps__mail_update_read_state`, `apps__mail_delete_message` | Completa | IDs e destino ou estado, resultado por mensagem | Full Access; excluir move para Lixo e mover pode trocar IDs |
| Abrir mensagem | `apps__mail_open_message` | Completa | ID, abertura no Mail | Full Access; altera a interface |
| Listar e buscar notas | `apps__notes_list_accounts`, `apps__notes_list_folders`, `apps__notes_search_notes` | Completa | Conta, pasta ou texto, lista paginada de notas | Notes Read Only; notas bloqueadas não mostram conteúdo |
| Ler nota e anexo | `apps__notes_read_note`, `apps__notes_get_attachment` | Parcial | ID ou título, formato e ID de anexo, conteúdo ou metadados | Notes Read Only; alguns anexos não têm leitura suportada |
| Criar ou editar nota | `apps__notes_write_note` | Parcial | Título, corpo, ID e pasta opcionais, nota alterada | Full Access; substitui o corpo e recusa notas bloqueadas ou com anexos |
| Excluir, restaurar ou abrir nota | `apps__notes_delete_note`, `apps__notes_restore_note`, `apps__notes_open_note` | Completa | ID e pasta opcional, resultado | Full Access para alterar; abrir muda a interface. Exclusão vai para Apagadas Recentemente |

## Controle da interface

| Operação Macuse | Meu Mac MCP | Estado | Entrada e saída | Permissão e efeitos |
|---|---|---|---|---|
| Listar apps e janelas | `computer__list_apps` | Parcial | Sem parâmetros, apps e IDs de janelas | Acessibilidade; janela pode desaparecer antes da próxima ação |
| Observar, localizar elementos e ler texto | `computer__get_app_state` | Parcial | App ou ID de janela, árvore e captura | Acessibilidade e Gravação de Tela; busca e leitura exigem interpretar a árvore |
| Clicar ou arrastar | `computer__click`, `computer__drag` | Completa | Índice ou coordenadas, resultado do envio | Acessibilidade; observar novamente antes de repetir |
| Digitar ou definir valor | `computer__type_text`, `computer__set_value` | Completa | Texto e alvo, resultado do envio | Acessibilidade; conferir foco e valor |
| Pressionar tecla ou rolar | `computer__press_key`, `computer__scroll` | Completa | Tecla ou direção, resultado do envio | Acessibilidade; o alvo pode mudar |
| Acionar menu ou controle | `computer__perform_secondary_action` | Parcial | Índice e ação disponível, resultado | Acessibilidade; depende das ações expostas pelo app |
| Navegar diálogos e gerenciar janelas | Sem ferramenta dedicada | Parcial | Usar estado, clique e teclas quando disponíveis | Acessibilidade; fechamento pode perder alterações |
| Abrir ou encerrar app | Sem ferramenta dedicada | Ausente | A observação pode iniciar um app; encerramento dedicado ausente | Avaliar necessidade antes de adicionar suporte |

## Ordem de trabalho

1. Listagem de calendários e observação do Finder validadas pelo gateway.
2. Validar busca de lembretes e eventos com períodos pequenos e paginação.
3. Validar busca e leitura de Mail e Notas, incluindo anexos e notas bloqueadas.
4. Priorizar busca de elementos na árvore e ações de janela se o uso real justificar.

Em falhas de escrita com resultado incerto, conferir o app antes de repetir. O envio de Mail pode ser aceito localmente sem confirmação de entrega. A ponte encaminha os erros do backend e não repete chamadas.
