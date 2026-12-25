# Plano de desenvolvimento: Meu Mac MCP

**Estado:** app instalado em `~/Applications/Meu Mac MCP.app`; OAuth migrado para o Keychain e Codex configurado. O gateway leu calendários após a autorização do macOS e observou o Finder com árvore e captura.

## Objetivo

Oferecer um MCP local para as tarefas mais úteis do Macuse, combinando backends abertos e mantendo o uso pessoal no Codex como primeiro alvo. O projeto usa Macuse como referência de capacidades; não promete paridade total por contagem de ferramentas.

## Estado atual

- O app compila em `Native/.build/Footbridge.app` e é instalado como Meu Mac MCP, mantendo o identificador `dev.footbridge.Footbridge`.
- As dependências Python estão instaladas em `modules/mac-cua/.venv`.
- `gateway.py` inicializa Meu Mac MCP e `mac-cua`, prefixa nomes com `apps__` e `computer__` e encaminha chamadas.
- Meu Mac MCP lista 75 ferramentas; `mac-cua`, 9; a conexão Macuse inventariada lista 69.
- O gateway usa OAuth com renovação automática e guarda tokens no Keychain. A leitura de Calendário foi confirmada após a troca de assinatura.
- O gateway enumera ferramentas ao iniciar, desativa `tools/list_changed` e remove `_meta` das definições.
- O gateway tenta iniciar cada backend isoladamente e mantém ferramentas dos backends saudáveis.

## Decisões aprovadas

- Se um backend falhar, manter disponível o backend saudável.
- Primeiro validar uma leitura tipada e uma observação da interface; deixar escritas para depois.
- Priorizar a matriz inicial em Calendário/Lembretes, Mail/Notas e controle da interface.
- Usar Codex e stdio MCP como primeira integração; manter distribuição local.

## Etapas

### 1. Isolar falhas de inicialização

Tentar iniciar cada backend de forma independente. Disponibilizar ferramentas somente dos backends que inicializaram. Registrar em `stderr` qual backend falhou, sem incluir chave nem conteúdo pessoal. Se nenhum backend iniciar, encerrar com um erro agregado e claro.

Manter `gateway.py` como adaptador: inicializar sessões, prefixar nomes, encaminhar chamadas e traduzir erros. A lógica Apple continua no Meu Mac MCP; Computer Use continua no `mac-cua`. Não criar ferramenta artificial de status nesta etapa.

### 2. Validar conexão local com operações sem escrita

1. Criar um cliente no Meu Mac MCP e conceder acesso somente de leitura ao Calendário. Concluído.
2. Executar `footbridge_oauth.py` para salvar os tokens localmente, fora do projeto. Concluído.
3. Conectar o Codex em Settings → Clients → Codex, com backup da configuração. Concluído.
4. Conferir as ferramentas visíveis conforme as permissões concedidas.
5. Fazer a leitura `apps__calendar_list_calendars`. Concluída pelo gateway local.
6. Observar o Finder com `computer__get_app_state`. Concluído com árvore e captura. Nesta sessão, o macOS atribui a solicitação ao ChatGPT/Codex, configurado para perguntar primeiro ao controlar o Finder.

**Critério de saída:** chamadas de ambos os backends funcionam; quando um deles está indisponível, o Codex ainda pode usar o outro e recebe um diagnóstico claro. Nenhuma ação de escrita entra neste marco.

### 3. Construir matriz de capacidades

Comparar Macuse, Meu Mac MCP e `mac-cua` operação por operação nos três grupos aprovados. Para cada linha, registrar estado (completa, parcial, ausente ou não verificada), entrada e saída, permissões, efeitos de escrita, riscos de resultado incerto e tratamento de erros.

A comparação por código está em [MATRIZ-CAPACIDADES.md](MATRIZ-CAPACIDADES.md). A validação no Mac continua na etapa 2.

Priorizar tarefas reais dentro de cada grupo. Números de ferramentas servem como inventário; não medem equivalência.

### 4. Implementar lacunas prioritárias

Implementar uma lacuna por vez no backend responsável. Para escritas, documentar efeitos e permissões antes de habilitá-las. Nunca repetir automaticamente uma escrita com resultado incerto. Manter no gateway apenas a lógica comum de integração.

### 5. Revisar capacidades opcionais

Depois do fluxo principal, verificar se o Codex suporta os metadados `_meta` usados pelas interfaces interativas do Meu Mac MCP. Encaminhar somente metadados compatíveis. Manter reinício do gateway como forma de atualizar ferramentas até haver necessidade concreta de notificações dinâmicas.

## Critérios gerais de pronto

- O Codex vê e chama ferramentas dos backends disponíveis.
- Falha de um backend não derruba o outro; falha de ambos encerra com diagnóstico claro.
- Tokens e chaves não aparecem em arquivos versionados nem em logs.
- Escritas e ações irreversíveis ficam fora do primeiro marco.
- Documentação reflete permissões, disponibilidade parcial e limitações observadas.
