# RF014 — Depósitos individuais

## 1. Objetivo

Implementar a estrutura de domínio, persistência e API
dos depósitos individuais associados às cápsulas coletivas.

Cada depósito representa uma memória pertencente
exclusivamente ao usuário que o criou.

Esta implementação estabelece a base para os futuros
fluxos de mídia, pagamento, criptografia, preservação,
selamento e abertura.

Versão prevista: 0.14.0.

## 2. Referências

- PROJECT_SPECIFICATION.md
- BUSINESS_RULES.md
- ARCHITECTURE.md
- SECURITY.md
- PENDING_DECISIONS.md
- RF011, RF012 e RF013.
- AGENTS.md e skills pertinentes.

Considerar especialmente as regras RN-002, RN-004,
RN-005, RN-006, RN-008, RN-009, RN-010, RN-011 e RN-012.

## 3. Diretrizes de implementação

Respeitar a arquitetura existente e as diretrizes
de simplicidade e eficiência do AGENTS.md.

Considerar a capacidade limitada da infraestrutura
inicial do Projeto Cápsula.

Priorizar convenções Rails, recursos nativos do
PostgreSQL e reutilização de componentes existentes.

Não introduzir serviços, dependências, abstrações
ou mecanismos distribuídos sem necessidade comprovada.

O Codex possui autonomia para decisões rotineiras
de implementação dentro da arquitetura aprovada.

Mudanças arquiteturais, novas dependências relevantes
e alterações nas regras de negócio exigem aprovação.

## 4. Modelagem dos depósitos

Criar a entidade Deposit, associada ao usuário
titular e à cápsula coletiva.

Estrutura mínima:

| Campo | Tipo | Obrigatório |
| --- | --- | --- |
| id | UUID | Sim |
| user_id | UUID | Sim |
| capsule_id | UUID | Sim |
| title | String | Não |
| status | String | Sim |
| created_at | Timestamp | Sim |
| updated_at | Timestamp | Sim |

Utilizar as convenções existentes para nomes,
identificadores, timestamps e constraints.

Regras:

- Cada depósito possui UUID próprio e permanente.
- Um usuário pode possuir múltiplos depósitos
  na mesma cápsula.
- Uma cápsula pode receber depósitos de múltiplos usuários.
- Não existe limite comercial de vagas.
- O titular é definido pela sessão autenticada.
- O titular e a cápsula associada não podem ser
  alterados após a criação do depósito.
- Não permitir transferência de titularidade.
- O título é opcional, com limite de 150 caracteres.
- Tratar título como texto simples, sem interpretação HTML.
- Não criar campos financeiros neste RF.

Criar foreign keys, constraints e índices
necessários às consultas previstas.

Não criar índices especulativos.

Não utilizar exclusão em cascata para depósitos.

## 5. Estado inicial

Implementar somente o estado:

- draft: depósito iniciado, ainda sem memória selada
  e sem compromisso financeiro confirmado.

O estado inicial deve ser definido pelo servidor.

Não permitir que o cliente determine ou altere
diretamente o estado do depósito.

Os estados futuros de processamento, aprovação,
pagamento, preservação, selamento, abertura e encerramento
serão definidos nos requisitos correspondentes.

Não implementar uma máquina de estados completa
antecipadamente.

Os estados de depósito, pagamento e processamento
de mídia deverão permanecer conceitualmente independentes.

## 6. Criação do depósito

Permitir a criação de depósitos por usuários
autenticados e elegíveis, utilizando os mecanismos
de autenticação existentes.

Validar:

- Existência da cápsula.
- Estado administrativo publicado.
- Período civil de participação vigente.
- Elegibilidade do usuário.
- Validade dos atributos recebidos.

Reutilizar as regras existentes de participação
e publicação da cápsula.

Não permitir novos depósitos em cápsulas:

- Em rascunho.
- Suspensas.
- Com período de participação encerrado.

A suspensão de uma cápsula não deve excluir
ou modificar automaticamente depósitos existentes.

O depósito criado neste RF não representa compra,
pagamento, reserva comercial ou garantia de selamento.

Como a operação comercial ainda não está habilitada,
disponibilizar a criação exclusivamente em DEV e TEST,
utilizando a autenticação real e dados sintéticos.

Não alterar commercial_available para true.

Não simular Capsule Keys operacionais, pagamentos
confirmados ou memórias preservadas.

## 7. Título e mensagem

O título poderá ser informado na criação e alterado
enquanto o depósito estiver em draft.

O título estará disponível exclusivamente ao titular
nas consultas privadas, inclusive antes da abertura.

A mensagem opcional faz parte do produto,
mas seu recebimento e armazenamento serão implementados
quando o fluxo criptográfico correspondente estiver
disponível.

Neste RF:

- Não aceitar mensagens privadas pela API.
- Não armazenar mensagens em texto puro.
- Não criar mecanismos criptográficos provisórios.
- Não registrar conteúdo privado em logs.

O vídeo também permanece fora do escopo deste RF.

## 8. Endpoints

Implementar os seguintes endpoints autenticados:

| Método | Endpoint | Finalidade |
| --- | --- | --- |
| POST | /api/v1/deposits | Criar depósito |
| GET | /api/v1/deposits | Listar depósitos do titular |
| GET | /api/v1/deposits/:id | Consultar depósito |
| PATCH | /api/v1/deposits/:id | Atualizar título |

### 8.1 Criação

Atributos permitidos:

- capsule_id
- title

Retornar HTTP 201 em caso de sucesso.

Não aceitar user_id, status, identificadores
ou timestamps definidos pelo cliente.

### 8.2 Listagem

Retornar exclusivamente os depósitos pertencentes
ao usuário autenticado.

Utilizar o padrão de paginação existente na API,
com ordenação determinística por data de criação
e UUID como critério de desempate.

Permitir filtro opcional por capsule_id.

Não incluir conteúdo privado, informações financeiras
ou dados de outros participantes.

Evitar consultas N+1.

### 8.3 Consulta individual

Retornar os metadados do depósito solicitado,
desde que pertença ao usuário autenticado.

Depósitos inexistentes e pertencentes a outro usuário
devem produzir a mesma resposta HTTP 404.

### 8.4 Atualização

Permitir exclusivamente a atualização do título,
enquanto o depósito estiver em draft.

Não permitir alteração de:

- UUID.
- Titular.
- Cápsula associada.
- Estado.
- Datas de criação.

Permitir a remoção do título opcional.

Utilizar os padrões existentes de validação,
respostas de erro, autenticação e proteção CSRF.

Não implementar endpoint DELETE neste RF.

## 9. Contrato de resposta

Disponibilizar os seguintes metadados:

- id
- capsule_id
- title
- status
- created_at
- updated_at

Utilizar os padrões existentes de serialização.

Não expor:

- Dados de outros usuários.
- Informações administrativas internas.
- Caminhos de storage.
- Chaves criptográficas.
- Dados financeiros inexistentes.
- Indicadores fictícios de preservação.

Manter respostas privadas sem cache compartilhado.

## 10. Integração com administração de cápsulas

Revisar as proteções implementadas nos RF011,
RF012 e RF013 relacionadas à alteração da data
de abertura e à retirada de publicação.

A existência da nova entidade Deposit não pode
invalidar silenciosamente essas proteções.

Substituir as premissas anteriores de inexistência
do domínio de depósitos por verificações explícitas
compatíveis com o estado atualmente implementado.

Um depósito draft sem mídia e sem pagamento
não constitui compromisso financeiro definitivo.

A retirada de publicação ou alteração autorizada
da data de abertura não deverá excluir o depósito.

A elegibilidade para novas operações deverá
ser reavaliada conforme o estado da cápsula.

Não alterar as regras aprovadas para cápsulas
com pagamentos confirmados ou em conciliação.

Essas operações ainda não existem neste RF.

Preservar os bloqueios preventivos necessários
para impedir que a futura introdução de pagamentos
permita alterações administrativas indevidas.

Não resolver integralmente a RT-033 neste RF.

Documentar a necessidade de integração transacional
entre pagamentos confirmados e alterações administrativas
antes da habilitação comercial.

Não conceder acesso administrativo generalizado
aos dados privados dos depósitos.

Caso seja necessário consultar a existência de depósitos
em operações administrativas, utilizar a solução mais
simples compatível com o isolamento existente.

## 11. Segurança e isolamento

Preservar a separação entre API pública
e API administrativa.

Os endpoints de depósitos são exclusivos
da API destinada aos clientes autenticados.

Manter menor privilégio nos acessos PostgreSQL.

Garantir que:

- O usuário não acesse depósitos de terceiros.
- A identificação do titular provenha da sessão.
- A administração não receba acesso ao conteúdo privado.
- O processo público não adquira permissões administrativas.
- Não sejam concedidos privilégios desnecessários.
- UUIDs não sejam tratados como mecanismos de autorização.

Não criar infraestrutura adicional de autenticação,
auditoria ou rate limiting sem necessidade concreta.

Reutilizar os mecanismos existentes quando pertinentes.

## 12. Concorrência e consistência

Garantir consistência entre criação de depósitos
e as operações administrativas que alteram
a elegibilidade da cápsula.

Utilizar transações e mecanismos PostgreSQL
existentes, respeitando os privilégios operacionais.

Evitar que uma criação concorrente ignore
uma suspensão ou retirada de publicação
já efetivada.

Preservar a possibilidade de múltiplos depósitos
legítimos do mesmo usuário na mesma cápsula.

Não introduzir bloqueios distribuídos,
filas ou serviços adicionais.

Não ampliar permissões de escrita sobre cápsulas
apenas para viabilizar mecanismos de concorrência.

Caso a solução exija alteração arquitetural relevante,
apresentar a proposta antes de implementá-la.

## 13. Fora do escopo

- Upload de vídeos.
- Processamento de vídeos.
- Recebimento de mensagens privadas.
- Aprovação de mídia.
- Armazenamento temporário de memórias.
- Limpeza automática após 24 horas.
- Criptografia de memórias.
- Derivação de chaves.
- Gestão de nonces.
- Pagamentos.
- Simulação de pagamentos.
- Selamento.
- Abertura de cápsulas.
- Reprodução e download.
- Exclusão de depósitos.
- Notificações.
- Contador público de memórias.
- Alterações na arquitetura de thumbnails.
- Refatorações não relacionadas.

Não antecipar funcionalidades dos próximos RFs.

## 14. Testes e critérios de aceitação

Criar ou atualizar os testes automatizados pertinentes.

Comprovar:

- Criação de depósito com título.
- Criação de depósito sem título.
- Múltiplos depósitos do mesmo usuário na mesma cápsula.
- Depósitos de usuários diferentes na mesma cápsula.
- Rejeição de usuário não autenticado ou inelegível.
- Rejeição de cápsula inexistente.
- Rejeição de cápsula não publicada ou suspensa.
- Rejeição de criação fora do período de participação.
- Listagem restrita ao titular.
- Paginação e filtro por cápsula.
- Consulta individual autorizada.
- Proteção contra acesso a depósitos de terceiros.
- Atualização e remoção do título opcional.
- Rejeição de atributos não autorizados.
- Preservação das associações permanentes.
- Integridade das foreign keys.
- Consistência das operações administrativas afetadas.
- Isolamento dos privilégios PostgreSQL envolvidos.
- Ausência de habilitação comercial.

Dimensionar os cenários de teste conforme
a complexidade e os riscos reais.

Executar testes direcionados durante a implementação.

Executar a regressão padrão após estabilizar
as alterações, conforme AGENTS.md.

Validar os contratos HTTP, migrations,
grants e mecanismos de concorrência afetados.

Não executar novamente as suítes especializadas
de criptografia, interoperabilidade, processamento
de vídeo ou storage de memórias se suas garantias
não forem afetadas.

Preservar as verificações obrigatórias da CI.

Reutilizar o ambiente de desenvolvimento e testes.

Evitar reconstruções Docker, recriações de ambientes
e reexecuções sem justificativa técnica.

## 15. Documentação

Atualizar a documentação efetivamente afetada:

- Banco de dados e relacionamentos.
- OpenAPI.
- Documentação do RF.
- CHANGELOG e versionamento.
- Backlog técnico, quando aplicável.

Preservar as pendências existentes:

- RT-032: interoperabilidade de valores monetários.
- RT-033: integração entre compromissos financeiros
  e operações administrativas.
- PD-14: horário exato de corte e pagamentos em trânsito.

Não considerar essas pendências resolvidas.

Não alterar documentos oficiais para ratificar
decisões não aprovadas.

## 16. Relatório de entrega

Apresentar:

- Resumo da implementação.
- Estrutura de banco criada.
- Endpoints disponibilizados.
- Decisões técnicas relevantes.
- Arquivos alterados.
- Testes executados e resultados reais.
- Falhas encontradas e correções.
- Validações não executadas e justificativas.
- Riscos, limitações e pendências.
- Critérios de aceitação atendidos.
- Versão resultante.

Para avaliação de eficiência desta entrega,
informar adicionalmente, quando disponível:

- Quantidade de execuções completas do RSpec.
- Quantidade de execuções direcionadas.
- Quantidade de builds Docker.
- Quantidade de containers temporários utilizados.
- Motivos das reexecuções relevantes.

Não criar scripts, relatórios adicionais ou mecanismos
de instrumentação exclusivamente para coletar essas métricas.

Não iniciar o RF015.