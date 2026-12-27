# Capsule Admin — UX administrativa v1.0

**27/12/2026 | Protótipo aprovado visualmente; autorização e implementação ainda precisam de homologação.** Seguir as regras de negócio, arquitetura, segurança e contratos atualizados do Capsule API. As rotas abaixo são referências de UI, não endpoints API.

## 1. Objetivo e fronteiras
Operar e monitorar a plataforma com clareza, menor complexidade e proteção das memórias. App independente do Web, acesso privado por VPN/firewall conforme arquitetura, contas administrativas separadas, 2FA obrigatório. Não expor rotas administrativas no processo público e não confiar em menus ocultos como controle de acesso. Nenhuma visualização/modificação rotineira de vídeos ou mensagens privadas, nenhum acesso antecipado genérico, nenhuma MASTER/chave operacional no navegador/log. Exceções legais/segurança exigem procedimento específico auditado.

## 2. Estrutura padrão
Header 64px, sidebar 256px/64px colapsável, Drawer mobile, conteúdo com padding/gap 24px; breadcrumbs em páginas hierárquicas. Layout de referência desktop, implementação responsiva mobile first. Menu:
- Geral: Visão geral, Cápsulas, Depósitos, Usuários.
- Operações: Pagamentos, Notificações, Aberturas, Prorrogações, Exclusões.
- Sistema: Monitoramento, Auditoria, Configurações.

## 3. Inventário
| Tela / rota de referência | Elementos e ações | Restrições |
|---|---|---|
| Login /admin (não autenticado) | conta admin + senha | 2FA obrigatório, erro seguro, sessões separadas |
| 2FA /admin/2fa | desafio/código | método final ainda pendente; código no HTML é fictício |
| Dashboard /admin | totais, indicadores, depósitos recentes, alertas | data/estado da medição; números não simulados em produção |
| Cápsulas /admin/capsulas | tabela, busca/filtro, data/preço/contagem/estado, detalhes | criação somente admin |
| Criar /admin/capsulas/nova | nome, descrição, capa (requisito de gestão; edição efetiva em RF), data, preço | rascunho, configuração e checklist real antes de publicar |
| Detalhe/editar /admin/capsulas/:id[/editar] | metadados, preparação operacional, publicação, suspensão de vendas | data imutável após primeiro depósito pago; não excluir/abrir antecipadamente cápsula paga |
| Depósitos /admin/depositos | ID, cápsula, data, estados, pagamento | filtros e paginação server-side quando necessário; sem conteúdo privado |
| Detalhe /admin/depositos/:id | metadados, preservação, pagamento, eventos operacionais | nenhuma thumbnail, player, mensagem ou link de download de vídeo |
| Usuários /admin/usuarios | consulta mínima de conta/contatos verificados | acesso conforme permissão; não expor senhas, códigos, dados privados desnecessários |
| Pagamentos /admin/pagamentos | transação, depósito, meio, valor, conciliação e falhas | não manipular dados de cartão; não forçar selo por confirmação manual fictícia |
| Notificações /admin/notificacoes | evento, canal, entrega, tentativa/falha | reenvio idempotente conforme RF; sem anexar memória |
| Aberturas /admin/aberturas | datas agendadas, status, falha/recuperação | automática conforme servidor; sem botão abrir antes da data |
| Prorrogações /admin/prorrogacoes | solicitação, elegibilidade, análise, autorização | excepcional 30 dias, titular validado, integridade e disponibilidade, auditoria |
| Exclusões /admin/exclusoes | fila, elegibilidade, confirmação, acompanhamento do worker | sem exclusão automática de selado; confirmar todas as cópias/versões |
| Monitoramento /admin/monitoramento | serviços, saúde, incidentes, integridade, backups | informações reais com instante; estado desconhecido não é saudável |
| Auditoria /admin/auditoria | data, evento, referência, operador/worker | não expor segredos ou conteúdo; acesso restrito |
| Configurações /admin/configuracoes | segurança, ambiente, preferências | sem gestão de MASTER ou segredos pelo frontend |
| Erro e indisponibilidade | orientação, retorno/retry | não vazar detalhes internos |

## 4. Fluxos críticos
### Publicação
Criar rascunho → parametrizar (UUID/salt/versão etc. conforme API, sem chaves no navegador) → validar configuração/chave operacional pelo processo seguro e integridade operacional → publicar mediante autorização real. A UI mostra somente checklist/status/metadados não secretos autorizados.
Após primeiro depósito pago, preservar data de abertura e impedir exclusão/abertura antecipada no fluxo normal. Permitir alterações autorizadas de nome, descrição, capa, preço de novas compras e suspensão de novas vendas sem afetar depósitos existentes. Campos e critérios exatos de publicação ainda pendentes (PD-18). Não copiar preços ou datas do protótipo.

### Conciliação e preservação
Exibir estados independentes de pagamento, processamento, preservação e selamento. Falha pós-pagamento exige tratamento sem perda de conteúdo pago. Temporários pagos/em conciliação não entram na limpeza automática. Só emitir sucesso quando a API confirmar. Indicar estado desconhecido, pendente, erro ou recuperação, conforme contratos; não criar transições por conveniência visual.

### Abertura e prorrogação
Acompanhar agendamento, recuperação e falhas de entrega; nenhuma ação ordinária de abertura antecipada. Prorrogação excepcional após validar titularidade e disponibilidade/integridade; autorização manual de 30 dias e auditoria. Retirar da fila de exclusão enquanto extensão vigorar. Granularidade, marco inicial e repetição pendentes. Bloquear corrida com autorização/worker de exclusão no servidor.

### Exclusão física
Somente após elegibilidade e autorização explícita, não automática para selados. Modal mostra alvo e consequências; confirmação adicional/reautenticação conforme RF (desenho de referência). Não autorizar pelo clique isolado, não pressupor sucesso imediato. Worker executa com verificação de cópias/versões e falhas. Estados finais só após confirmação real; acompanhar tentativas e incidentes. Auditar ações sem carregar segredo/conteúdo. Não apresentar a ação “Simular worker” do HTML como comando obrigatório de produção.

### Monitoramento e auditoria
API, PostgreSQL, workers/Solid Queue, agendador, storages, pagamentos, notificações, backups/PITR e incidentes. Mostrar data de atualização e escopo; semáforo textual+ícone, métricas reais, estados indisponível/desconhecido. Acompanhar integridade sem abrir vídeo em claro; custos e frequência de verificação/recuperação pendentes. Não afirmar que instâncias DEV no mesmo host são redundância física. Gestão de recuperação e backup conforme arquitetura/segurança, sem segredos na interface.

## 5. Padrões de tabela e operações
Busca, filtros, ordenação, paginação, feedback carregando/vazio/erro e ações por registro; 10/25/50 como referência. Detalhe rápido em drawer, tarefas longas em página. Sem dados reais nos ambientes DEV/STAGING. Tratar permissão negada e mudança de estado concorrente do servidor; atualização visual não substitui controle de acesso. Ações críticas nunca dependem apenas de botão oculto ou de cor.

## 6. Critérios de aceite
- Login administrativo exige segunda etapa real; controle de autorização validado na API. A interface pública não expõe a navegação Admin.
- Operações críticas preservam regras, consentimentos, estados auditáveis, confirmação adicional e proteção contra duplicidade/corrida.
- Nenhuma tela/erro/log de administração reproduz conteúdo de vídeo privado ou revela chaves.
- Testar filtros, paginação, tabela larga, responsividade, foco/modal, falhas, loading e sem dados; testes relevantes por RF.
- A captura prototype/admin.png e o HTML fornecem composição visual; valores de exemplo, botões de simulação, sessão local e 2FA fictício não são recursos de produção.
