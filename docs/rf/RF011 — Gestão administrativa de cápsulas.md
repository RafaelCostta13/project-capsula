# RF011 — Gestão administrativa de cápsulas

## 1. Identificação

- Projeto: Capsule API
- Requisito: RF011
- Dependências: RF004 e RF010
- Versão de referência: 0.11.0
- Ambiente: DEV/test

## 2. Objetivo

Implementar a criação, consulta, listagem e edição
administrativa de cápsulas coletivas.

Estabelecer a modelagem e as operações iniciais
do domínio das cápsulas, preservando o isolamento,
a autorização e a auditoria introduzidos no RF010.

Todas as cápsulas permanecerão em rascunho.

## 3. Referências

Seguir o AGENTS.md e consultar:

- docs/project/BUSINESS_RULES.md.
- docs/project/ARCHITECTURE.md.
- docs/project/SECURITY.md.
- docs/project/PENDING_DECISIONS.md.
- docs/project/TECHNICAL_REVIEW_BACKLOG.md.
- docs/database/POSTGRESQL_ACCESS.md.
- Relatórios RF004 e RF010.

Observar especialmente:

- RN-001: criação exclusivamente administrativa.
- RN-002: capacidade comercial ilimitada.
- RN-003: definição da data de abertura.
- RN-004: prazo de participação.
- RN-005: restrições após o primeiro depósito pago.
- RN-011: preço individual por depósito.
- RN-023: privacidade das memórias.

Preservar PD-05, PD-14 e PD-18.

Utilizar as skills database-documentation e
api-documentation.

## 4. Requisitos funcionais

### 4.1 Criação de cápsulas

Permitir que administradores habilitados, autenticados
com MFA e explicitamente autorizados criem cápsulas.

A cápsula deverá representar uma entidade coletiva,
independente dos futuros depósitos individuais.

Informações cadastrais:

- Nome.
- Descrição.
- Data de abertura.
- Preço por depósito.
- Moeda.

O nome deverá ser obrigatório.

Permitir que os demais campos ainda estejam
incompletos durante a elaboração do rascunho.

Validar os campos sempre que informados.

A completude obrigatória para publicação será
definida no RF012.

Gerar UUID permanente e registrar o administrador
responsável pela criação.

A identidade do administrador deverá ser obtida
da sessão autenticada, nunca do corpo da requisição.

Criar exclusivamente no estado draft.

Não impor limite de quantidade de depósitos
ou participantes.

### 4.2 Data de abertura

Representar a data de abertura como Date.

Quando informada ou alterada, deverá corresponder
a uma data futura, considerando o calendário
de America/Sao_Paulo.

Não estabelecer:

- Prazo comercial máximo em anos.
- Horário personalizado de abertura.
- Instante definitivo de abertura em UTC.
- Horário de encerramento das vendas.

Não ratificar as propostas ainda pendentes
da PD-14.

Não implementar agendamento ou abertura automática.

### 4.3 Preço por depósito

Permitir definir o preço individual de cada vídeo
depositado na cápsula.

Utilizar representação monetária exata em centavos,
com número inteiro e moeda explícita.

Adotar BRL como moeda inicial do perfil DEV.

Quando informado, o preço deverá ser positivo
e representável pelo tipo utilizado no banco.

Não aceitar valores fracionários em centavos,
negativos ou formatos monetários ambíguos.

Não utilizar float para cálculos monetários.

Não definir preço comercial padrão, descontos,
taxas, parcelamento ou valores mínimos comerciais.

O preço cadastrado será referência para novas
compras futuras, sem implicar alteração retroativa
de pagamentos já realizados.

### 4.4 Consulta administrativa

Permitir:

- Listar cápsulas.
- Consultar uma cápsula pelo UUID.
- Pesquisar pelo nome.
- Filtrar pelo estado e data de abertura.
- Ordenar por campos explicitamente permitidos.

Utilizar paginação com limite máximo por requisição
e ordenação determinística.

Não exigir unicidade do nome da cápsula.

Retornar somente metadados autorizados.

Não consultar ou expor conteúdos privados,
segredos, credenciais ou dados desnecessários
do administrador responsável.

### 4.5 Edição

Permitir alterar os seguintes campos em rascunhos:

- Nome.
- Descrição.
- Data de abertura.
- Preço por depósito.
- Moeda, dentro do perfil autorizado.

Não permitir alteração de:

- UUID.
- Administrador responsável pela criação.
- Data original de criação.
- Estado por meio de edição genérica.

Utilizar controle de concorrência otimista,
com lock_version ou mecanismo equivalente.

Exigir versão atual nas solicitações de edição.

Retornar conflito quando a edição utilizar
uma versão desatualizada.

Impedir sobrescrita silenciosa de alterações
realizadas por outro administrador.

Operações futuras fora do estado draft deverão
possuir regras próprias.

### 4.6 Restrições de ciclo de vida

Neste requisito, não disponibilizar operações de:

- Publicação.
- Suspensão de vendas.
- Abertura.
- Exclusão.
- Transição arbitrária de estado.

A RN-005 deverá permanecer registrada como
invariante obrigatória para os futuros RFs.

Após o primeiro depósito pago:

- A data de abertura não poderá ser alterada.
- A cápsula não poderá ser excluída.
- Não será permitida abertura antecipada ordinária.
- Alterações de preço afetarão somente novas compras.

Não criar depósitos ou pagamentos fictícios
para implementar antecipadamente essas regras.

## 5. Requisitos técnicos

### 5.1 Persistência

Evoluir a tabela capsules existente.

Adicionar os campos necessários para:

- Preço em centavos.
- Moeda.
- Estado.
- Controle de concorrência.

Preservar os campos e relacionamentos existentes.

Utilizar migrations incrementais, constraints,
índices e integridade referencial pertinentes.

Aplicar valores seguros aos registros legados,
mantendo-os em rascunho.

Não atribuir preços ou datas fictícias aos registros.

Garantir a imutabilidade da identidade e da autoria
por mecanismos apropriados à modelagem.

Não armazenar vídeos, imagens ou chaves criptográficas
na tabela capsules.

### 5.2 Autorização administrativa

Utilizar exclusivamente a API administrativa.

Adicionar permissões específicas para:

- capsules.read
- capsules.create
- capsules.update

Os nomes poderão seguir a convenção implementada
no RF010.

Preservar a negação por padrão.

Não conceder automaticamente as novas permissões
a todos os administradores.

Utilizar o mecanismo controlado de atribuição
de permissões do RF010.

Exigir reautenticação administrativa por senha
e TOTP para alterações da data de abertura
e do preço de cápsulas existentes.

Utilizar provas vinculadas à sessão e finalidade,
conforme a infraestrutura existente.

### 5.3 Permissões PostgreSQL

Atualizar os grants de forma incremental.

A credencial capsule_admin deverá receber somente
as permissões necessárias às operações deste RF.

Não conceder DELETE sobre capsules.

Restringir alterações de colunas imutáveis.

Não ampliar as permissões de capsule_public
ou capsule_worker sem necessidade.

Preservar as demais fronteiras de segurança
estabelecidas no RF010.

Atualizar a matriz POSTGRESQL_ACCESS.md.

### 5.4 Auditoria

Reutilizar o mecanismo de auditoria administrativa
introduzido no RF010.

Registrar:

- Criação da cápsula.
- Alterações cadastrais.
- Alteração da data de abertura.
- Alteração do preço.

Registrar identidade do administrador, UUID da
cápsula, instante UTC, correlação e valores
anteriores e posteriores dos campos alterados,
quando pertinentes.

Não registrar credenciais, provas MFA ou
conteúdos integrais de requisições.

Garantir consistência transacional entre
a alteração e seu evento de auditoria.

Falha na auditoria obrigatória deverá impedir
a confirmação da operação correspondente.

### 5.5 Contratos HTTP

Implementar os endpoints administrativos:

    POST  /api/v1/admin/capsules
    GET   /api/v1/admin/capsules
    GET   /api/v1/admin/capsules/:id
    PATCH /api/v1/admin/capsules/:id

Utilizar os padrões de autenticação, autorização,
validação e respostas HTTP existentes.

Documentar paginação, filtros, ordenação,
controle de versão e erros no admin.openapi.yaml.

Não registrar essas rotas no processo público.

Não criar endpoints públicos de catálogo.

## 6. Fora do escopo

Não implementar:

- Upload ou processamento de imagens de capa.
- Publicação de cápsulas.
- Catálogo público.
- Exclusão de cápsulas.
- Depósitos individuais.
- Upload ou processamento de vídeos.
- Pagamentos.
- Histórico comercial de preços.
- Criptografia de memórias.
- Geração ou importação de Capsule Keys.
- Agendamento de abertura.
- Notificações comerciais.
- Frontend administrativo.

Não criar estruturas antecipadas para
funcionalidades fora deste requisito.

## 7. Testes e critérios de aceitação

Seguir a estratégia de testes do AGENTS.md.

Implementar testes unitários e automatizados
pertinentes às novas funcionalidades.

Validar especialmente:

- Criação exclusivamente administrativa.
- Validação dos campos cadastrais.
- Representação monetária exata.
- Estado inicial draft.
- Consulta, filtros e paginação.
- Edição dos campos autorizados.
- Proteção dos campos imutáveis.
- Conflitos de edição concorrente.
- Permissões administrativas específicas.
- Reautenticação nas alterações sensíveis.
- Auditoria e atomicidade das alterações.
- Ausência de publicação e exclusão.

Executar testes das novas operações utilizando
a credencial operacional capsule_admin.

Não utilizar exclusivamente capsule_migrate
como evidência de funcionamento operacional.

Comprovar que capsule_public não consegue
executar as novas operações administrativas.

Validar somente os grants adicionados ou alterados
e seus impactos nas permissões existentes.

Executar a regressão padrão e as verificações
de qualidade e segurança pertinentes.

### 7.1 Validação residual do RF010

Executar um smoke test direcionado da integração S3
devido às alterações anteriores de redes e
credenciais operacionais.

Utilizar a configuração atual da aplicação e
os dois storages SeaweedFS DEV.

Comprovar, com conteúdo sintético:

- Conectividade com o storage primário.
- Conectividade com o storage secundário.
- Escrita e leitura pelo adaptador existente.
- Integridade do conteúdo recuperado.

Executar com o perfil operacional autorizado,
sem ampliar privilégios apenas para o teste.

Não repetir toda a suíte especializada S3
quando o smoke test for suficiente.

Registrar o resultado no backlog técnico.

Investigar eventuais falhas antes de considerar
essa validação concluída.

### 7.2 Critérios de aceitação

- [ ] Administradores autorizados criam cápsulas.
- [ ] Cápsulas são criadas exclusivamente em draft.
- [ ] Nome, descrição, abertura e preço são suportados.
- [ ] Valores monetários são armazenados exatamente.
- [ ] Identidade e autoria permanecem protegidas.
- [ ] Listagem, consulta e edição estão funcionais.
- [ ] Edições concorrentes não causam sobrescrita silenciosa.
- [ ] Operações sensíveis exigem reautenticação.
- [ ] Permissões PostgreSQL são suficientes e restritas.
- [ ] Auditoria é consistente com as alterações.
- [ ] API pública permanece isolada.
- [ ] Nenhuma publicação ou exclusão foi disponibilizada.
- [ ] Smoke test dos dois storages foi executado.
- [ ] Testes pertinentes e regressão foram aprovados.
- [ ] Banco, contratos e documentação estão sincronizados.

Preservar as verificações obrigatórias da CI.

Não exigir testes completos de criptografia,
processamento de vídeos, carga, recuperação
de desastres ou infraestrutura administrativa
sem impacto identificado.

## 8. Documentação e relatório

Atualizar a documentação utilizando as skills
pertinentes.

Manter sincronizados:

- Schema, catálogo e diagrama do banco.
- Matriz de permissões PostgreSQL.
- OpenAPI administrativo.
- README e CHANGELOG.
- Backlog de revisão técnica.

Registrar no backlog, caso ainda não contemplado,
a necessidade de validar novas operações com
credenciais operacionais não privilegiadas.

Registrar os resultados do smoke test S3
relacionado às alterações do RF010.

Criar:

    docs/rf/RF011.md

Apresentar resumo da implementação, decisões,
alterações realizadas, testes executados,
resultados, limitações e critérios de aceitação.

Não declarar testes não executados como aprovados.

Não iniciar automaticamente o RF012.