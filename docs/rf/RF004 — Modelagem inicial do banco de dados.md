# RF004 — Modelagem inicial do banco de dados

## 1. Identificação

- Projeto: Capsule API
- Repositório: capsule-api
- Requisito: RF004
- Título: Modelagem inicial do banco de dados
- Dependências: RF001, RF002 e RF003
- Versão de referência: 0.4.0
- Ambiente: DEV

## 2. Objetivo

Estabelecer a modelagem conceitual global do banco de
dados da Capsule API e implementar as entidades
fundamentais dos domínios de usuários, contatos,
administração e cápsulas.

A estrutura deverá permitir evolução incremental,
preservando integridade, segurança, privacidade,
escalabilidade horizontal e independência entre domínios.

Não implementar antecipadamente tabelas que dependam
de decisões comerciais, criptográficas ou operacionais
ainda pendentes.

Não implementar endpoints comerciais neste requisito.

## 3. Documentação de referência

Consultar as seções pertinentes de:

- AGENTS.md.
- README.md.
- docs/project/PROJECT_SPECIFICATION.md.
- docs/project/ARCHITECTURE.md.
- docs/project/BUSINESS_RULES.md.
- docs/project/SECURITY.md.
- docs/project/PENDING_DECISIONS.md.
- docs/project/ROADMAP.md.
- docs/database/README.md.
- docs/database/SCHEMA.md.
- docs/architecture/SCALABILITY.md.
- docs/architecture/STORAGE_ARCHITECTURE.md.
- docs/architecture/STORAGE_INTERFACE.md.
- docs/rf/RF001.md.
- docs/rf/RF002.md.
- docs/rf/RF003.md.

Consultar, para planejamento conceitual dos domínios
criptográficos:

- docs/crypto/CAPSULE_API_INTEGRATION.md.
- docs/crypto/CAPSULE_PARAMETERS_FORMAT.md.
- docs/crypto/VERSIONING.md.
- docs/crypto/ENCRYPTION_FORMAT.md.

Não implementar os contratos criptográficos neste RF.

Utilizar obrigatoriamente a skill:

    .agents/skills/database-documentation/SKILL.md

Utilizar outras skills somente quando suas
responsabilidades forem efetivamente afetadas.

Não carregar documentação irrelevante ao requisito.

Não modificar decisões oficiais unilateralmente.

## 4. Preservação das entregas anteriores

Preservar integralmente:

- Rails API Only.
- PostgreSQL.
- Puma.
- Solid Queue.
- Docker Compose.
- Separação entre API e workers.
- Escalabilidade horizontal.
- Isolamento dos ambientes.
- Migrações controladas.
- Health checks existentes.
- Infraestrutura SeaweedFS DEV.
- Camada Storage do RF003.
- Contratos internos de armazenamento.
- Contrato OpenAPI existente.
- Testes automatizados existentes.
- Verificadores criptográficos herdados.

Não alterar o funcionamento do Solid Queue.

Não alterar a configuração de storage sem necessidade
diretamente relacionada ao requisito.

Não atualizar dependências indiscriminadamente.

## 5. Estratégia de modelagem

Utilizar PostgreSQL como fonte de verdade dos dados
estruturados da aplicação.

Adotar:

- Modelagem relacional.
- Normalização adequada.
- Integridade referencial.
- Foreign keys.
- Constraints.
- Índices apropriados.
- Identificadores UUID.
- Transações quando necessárias.
- Convenções nativas do Active Record.
- Nomenclatura consistente em inglês.

Evitar:

- Duplicação desnecessária de dados.
- Campos JSONB para substituir relacionamentos
  relacionais bem definidos.
- Modelagem genérica baseada em chave e valor.
- Relacionamentos polimórficos sem necessidade.
- Tabelas comerciais prematuras.
- Triggers genéricas desnecessárias.
- Abstrações excessivas.
- Dependência de estado mantido exclusivamente
  na memória de processos Rails.

## 6. Modelagem conceitual global

Elaborar uma modelagem conceitual dos seguintes domínios:

### Identidade e segurança

- Usuários.
- E-mails.
- Contato WhatsApp.
- Credenciais de autenticação.
- Sessões.
- Verificação de contatos.
- Recuperação de conta.
- Autenticação multifator.

### Administração

- Administradores.
- Permissões.
- Autenticação administrativa.
- Operações sensíveis.
- Auditoria.

### Cápsulas

- Cápsulas coletivas.
- Catálogo.
- Data de abertura.
- Configuração comercial.
- Estados operacionais.
- Publicação.
- Suspensão de novas vendas.

### Criptografia

- Parâmetros públicos de derivação.
- Identidade histórica das chaves.
- Gerações criptográficas.
- Referências ao futuro cofre.
- Associação entre objetos e chaves históricas.

### Depósitos

- Titularidade.
- Associação à cápsula.
- Vídeo obrigatório.
- Título opcional.
- Mensagem opcional.
- Estados de processamento.
- Estados de pagamento.
- Selamento.
- Abertura.
- Expiração.
- Prorrogação.

### Armazenamento

- Identidade dos objetos.
- Referências aos storages.
- Tamanho dos objetos.
- SHA-256.
- Versões criptográficas.
- Cópias redundantes.
- Estados de integridade.
- Reconciliação de resultados incertos.
- Recuperação de cópias.

### Pagamentos

- Transações.
- Preço contratado.
- Confirmações.
- Conciliação.
- Eventos externos.
- Reembolsos.
- Disputas.

### Notificações

- Eventos de comunicação.
- Destinatários.
- Canais.
- Tentativas.
- Resultados de entrega.

### Preservação e operações

- Verificações de integridade.
- Abertura programada.
- Autorizações de prorrogação.
- Autorizações de exclusão.
- Execução de exclusões.
- Incidentes.
- Eventos auditáveis.

A modelagem deverá distinguir claramente:

- Regras aprovadas.
- Entidades previstas.
- Relacionamentos propostos.
- Decisões ainda pendentes.
- Tabelas efetivamente implementadas.

Não tratar a modelagem conceitual como autorização
para implementar todos os domínios.

## 7. Identificadores UUID

Utilizar UUID como chave primária das novas entidades
comerciais.

Preservar a configuração estabelecida no RF001.

Utilizar geração de UUID v4 compatível com PostgreSQL
e Ruby on Rails.

Garantir:

- Identificadores permanentes.
- Geração segura.
- Ausência de dependência de identificadores
  sequenciais centralizados pela aplicação.
- Foreign keys com tipos compatíveis.
- Compatibilidade com múltiplas instâncias Rails.
- Imutabilidade dos identificadores após criação.

A identidade de um usuário não deverá depender:

- Do e-mail.
- Do WhatsApp.
- Do nome.
- De outros dados cadastrais mutáveis.

Não alterar as chaves primárias das tabelas técnicas
existentes do Solid Queue.

Não confundir UUID com mecanismo de autorização.

A posse de um UUID não concede acesso ao recurso.

## 8. Convenções de banco de dados

Utilizar:

- Nomes de tabelas no plural.
- Nomes de campos em snake_case.
- Chaves primárias denominadas id.
- Foreign keys denominadas conforme o relacionamento.
- created_at e updated_at quando aplicáveis.
- Horários armazenados em UTC.
- Tipos PostgreSQL apropriados.

Utilizar nomes explícitos e consistentes para índices
e constraints quando necessário.

Não utilizar valores de ponto flutuante para
representação de preços.

Não utilizar campos de texto para armazenar datas
ou horários.

Não armazenar arquivos binários comerciais
diretamente no PostgreSQL.

## 9. Tabelas efetivamente implementadas

Implementar somente:

- users.
- user_emails.
- user_phones.
- admin_users.
- capsules.

As demais entidades deverão permanecer exclusivamente
na documentação conceitual.

Não criar tabelas vazias para domínios futuros.

Não criar models de tabelas que ainda não existam.

## 10. Tabela users

Representar a identidade permanente do cliente.

Estrutura inicial proposta:

| Campo | Tipo | Obrigatório |
| --- | --- | --- |
| id | UUID | Sim |
| name | String | Sim |
| adult_declared_at | Datetime | Não |
| created_at | Datetime | Sim |
| updated_at | Datetime | Sim |

### 10.1 Identidade

O UUID deverá ser permanente.

O nome poderá ser alterado futuramente sem alterar
a identidade do usuário.

Não utilizar o nome como identificador único.

Validar ausência de nomes vazios ou compostos
exclusivamente por espaços.

Definir limite técnico razoável de comprimento
e documentar a decisão.

### 10.2 Declaração de maioridade

O campo adult_declared_at representa exclusivamente
o registro temporal de uma declaração de maioridade.

Não representa:

- Verificação documental.
- Confirmação independente da idade.
- Aceitação de termos de uso.
- Consentimento geral para tratamento de dados.

A nulabilidade permite representar registros ainda
não concluídos durante o futuro fluxo cadastral.

Não permitir que a existência do registro seja
interpretada como conta habilitada ou verificada.

A verificação de idade permanece dependente das
decisões oficiais correspondentes.

### 10.3 Restrições de privacidade

Não adicionar campos para:

- CPF.
- RG.
- Endereço residencial.
- Geolocalização.
- Biometria.
- Dados bancários.
- Dados de cartão.
- Perfil publicitário.
- Reconhecimento facial.

Não implementar data de nascimento obrigatória
sem decisão aprovada.

### 10.4 Campos futuros

Não implementar neste RF:

- password_digest.
- Tokens.
- Credenciais.
- Estados definitivos de autenticação.
- Segredos TOTP.
- Códigos de recuperação.
- Dados de sessões.
- Aceites jurídicos definitivos.

Esses campos e entidades serão definidos pelos
requisitos responsáveis pelos respectivos fluxos.

## 11. Tabela user_emails

Representar os endereços de e-mail associados
a cada usuário.

Estrutura inicial proposta:

| Campo | Tipo | Obrigatório |
| --- | --- | --- |
| id | UUID | Sim |
| user_id | UUID | Sim |
| email | String | Sim |
| verified_at | Datetime | Não |
| created_at | Datetime | Sim |
| updated_at | Datetime | Sim |

### 11.1 Relacionamento

Um usuário poderá possuir múltiplos endereços
de e-mail.

Cada endereço deverá pertencer a exatamente
um usuário.

Implementar foreign key para users.

### 11.2 Normalização

Estabelecer uma política explícita de normalização
de e-mails.

Para o perfil inicial, utilizar comparação
insensível a maiúsculas e minúsculas.

Aplicar normalização consistente antes da
persistência e da futura consulta de login.

Documentar as limitações dessa política.

Não remover arbitrariamente:

- Pontos.
- Sufixos com sinal de mais.
- Caracteres válidos do endereço.

Não aplicar regras exclusivas de determinados
provedores de e-mail.

Não assumir que normalização comprova a existência
ou titularidade do endereço.

### 11.3 Unicidade

Garantir unicidade global do endereço normalizado
entre os registros de clientes.

A proteção deverá existir no PostgreSQL,
não somente em validações Active Record.

Dois usuários não poderão possuir simultaneamente
o mesmo endereço normalizado.

Validar concorrência de inserções.

A verificação de unicidade deverá permanecer
segura com múltiplas instâncias da API.

### 11.4 Quantidade de contatos

A regra comercial aprovada estabelece:

- Mínimo de dois e-mails verificados.
- Máximo de cinco e-mails verificados.

Não exigir dois e-mails verificados na criação
isolada do registro users.

Permitir que o futuro fluxo cadastral verifique
os contatos progressivamente.

Não implementar neste RF:

- Ativação de contas.
- Envio de códigos.
- Verificação de titularidade.
- Alteração sensível de contatos.
- Limpeza de contatos não verificados.
- Política de reserva de e-mails.
- Reutilização de endereços removidos.

Documentar que a quantidade de contatos precisará
ser protegida transacionalmente nos requisitos
de cadastro e gerenciamento de contas.

Não utilizar validações simples de contagem como
garantia contra inserções concorrentes.

### 11.5 Verificação

O campo verified_at poderá permanecer nulo.

Um valor presente representa o registro de uma
verificação realizada por fluxo autorizado futuro.

Não implementar métodos públicos que permitam
marcar um e-mail como verificado sem controles.

Não definir um e-mail principal neste RF.

A estratégia de comunicação com múltiplos
endereços permanece dependente de PD-17.

## 12. Tabela user_phones

Representar o contato WhatsApp associado
ao usuário.

Estrutura inicial proposta:

| Campo | Tipo | Obrigatório |
| --- | --- | --- |
| id | UUID | Sim |
| user_id | UUID | Sim |
| phone_number | String | Sim |
| verified_at | Datetime | Não |
| created_at | Datetime | Sim |
| updated_at | Datetime | Sim |

### 12.1 Relacionamento

Cada registro deverá pertencer a um usuário.

Cada usuário poderá possuir, nesta modelagem
inicial, no máximo um registro corrente.

Implementar:

- Foreign key para users.
- Índice único em user_id.

Permitir ausência temporária do contato durante
o futuro processo de cadastro.

A existência de um telefone não significa
que ele esteja verificado.

### 12.2 Formato

Adotar representação textual internacional
compatível com E.164.

Exemplo exclusivamente sintético:

    +5511000000000

Não armazenar números de telefone como inteiros.

Preservar o prefixo internacional.

Não presumir que todos os usuários sejam brasileiros.

Validar a estrutura do número sem alegar que a
validação estrutural comprova sua existência,
titularidade ou disponibilidade no WhatsApp.

Não adicionar integração externa para validação.

### 12.3 Unicidade global

Não impor unicidade global de phone_number
sem aprovação explícita dessa regra comercial.

A regra existente exige um WhatsApp verificado
por usuário, mas não define expressamente se
um número poderá estar associado a várias contas.

Registrar essa questão para os requisitos futuros
de cadastro e recuperação de conta.

### 12.4 Alteração do contato

Não implementar o fluxo de alteração do WhatsApp.

A futura substituição deverá preservar os controles
de identidade e verificação exigidos pelas regras
oficiais.

Não interpretar o índice único em user_id como
solução definitiva de gerenciamento de alterações.

## 13. Tabela admin_users

Representar a identidade administrativa.

As contas administrativas deverão permanecer
independentes das contas públicas.

Estrutura inicial proposta:

| Campo | Tipo | Obrigatório |
| --- | --- | --- |
| id | UUID | Sim |
| name | String | Sim |
| email | String | Sim |
| created_at | Datetime | Sim |
| updated_at | Datetime | Sim |

### 13.1 Separação administrativa

Não representar administradores como usuários
públicos com um atributo admin = true.

Utilizar entidade administrativa própria.

Não criar relacionamento obrigatório entre
admin_users e users.

A separação de tabelas não substitui:

- Separação de autenticação.
- Autorização.
- Isolamento de rotas.
- Restrições de rede.
- Credenciais de infraestrutura independentes.

Esses mecanismos serão implementados nos
requisitos específicos de segurança.

### 13.2 E-mail administrativo

Normalizar o endereço conforme política
documentada.

Garantir unicidade dentro do domínio
administrativo por meio de constraint ou
índice único apropriado.

Não estabelecer unicidade cruzada entre os
domínios público e administrativo sem
decisão explícita.

### 13.3 Segurança futura

O segundo fator de autenticação será obrigatório
para contas administrativas.

Não implementar neste RF:

- Senhas administrativas.
- TOTP.
- Sessões.
- Tokens.
- Permissões definitivas.
- Papéis administrativos.
- Recuperação de conta.
- Usuário administrador padrão.

Não criar credenciais padrão.

Não criar seeds com administradores reais.

Não permitir login administrativo neste RF.

## 14. Tabela capsules

Representar a identidade fundamental das
cápsulas coletivas.

Estrutura inicial proposta:

| Campo | Tipo | Obrigatório |
| --- | --- | --- |
| id | UUID | Sim |
| created_by_admin_id | UUID | Sim |
| name | String | Sim |
| description | Text | Não |
| opening_date | Date | Não |
| created_at | Datetime | Sim |
| updated_at | Datetime | Sim |

### 14.1 Identidade

O UUID da cápsula deverá ser permanente.

O UUID será utilizado futuramente como parte
dos parâmetros públicos de derivação.

Garantir compatibilidade com UUID v4 canônico
exigido pelo perfil criptográfico de desenvolvimento.

Não gerar parâmetros criptográficos neste RF.

### 14.2 Responsabilidade administrativa

A cápsula deverá estar associada ao registro
administrativo responsável pela sua criação.

Implementar foreign key de created_by_admin_id
para admin_users.

A existência dessa associação não substitui
autorização administrativa.

Não disponibilizar endpoint de criação.

### 14.3 Nome

O nome deverá ser obrigatório.

Rejeitar valores vazios ou compostos
exclusivamente por espaços.

Definir limite técnico razoável.

Não exigir unicidade global do nome sem
regra comercial aprovada.

O nome não deverá ser utilizado como
identificador criptográfico.

### 14.4 Descrição

Permitir descrição textual opcional nesta
estrutura inicial.

Os campos obrigatórios para publicação
serão definidos no requisito correspondente.

Não armazenar HTML executável.

A validação de apresentação e sanitização
de conteúdo será tratada posteriormente.

### 14.5 Data de abertura

Utilizar opening_date do tipo Date para
representar a data comercial de abertura.

Permitir valor nulo nesta fundação, destinada
à futura preparação administrativa.

Não considerar uma cápsula incompleta como
publicada ou disponível para participação.

Não definir ainda o instante UTC definitivo
de abertura.

Não ratificar unilateralmente:

- Abertura à meia-noite.
- Fuso horário comercial.
- Horário de corte.
- Pagamentos em trânsito.

Essas definições pertencem a PD-14.

Documentar que os futuros jobs de abertura
utilizarão um instante UTC determinado pelas
regras comerciais aprovadas.

Não implementar agendamento neste RF.

### 14.6 Preço

A regra comercial determina que o preço
será definido pela administração por cápsula.

Não implementar a configuração definitiva
de preço neste RF.

Documentar como proposta futura:

- Valor em unidade monetária mínima.
- Código de moeda.
- Preservação do preço contratado por depósito.
- Alterações de preço sem modificar compras
  previamente realizadas.

Não definir gateway, parcelamento, taxas,
moeda definitiva ou regras de reembolso.

### 14.7 Campos futuros

Não adicionar neste RF:

- Estados definitivos de publicação.
- Preço.
- Capa.
- Identificadores de storage.
- Salt criptográfico.
- Capsule Key.
- MASTER.
- Datas calculadas de encerramento.
- Horário de corte.
- Quantidade de depósitos.
- Indicadores de pagamento.
- Contadores de nonce.

A modelagem dessas responsabilidades deverá
ocorrer nos requisitos correspondentes.

### 14.8 Imutabilidade futura

Documentar a regra RN-005:

Após o primeiro depósito pago, a data de
abertura da cápsula não poderá ser alterada.

Como os depósitos e pagamentos ainda não
existem, não implementar mecanismos provisórios
para simular essa condição.

A garantia deverá ser implementada de maneira
transacional quando os domínios dependentes
estiverem disponíveis.

## 15. Relacionamentos

Implementar os relacionamentos Active Record:

### User

    has_many :user_emails
    has_one :user_phone

### UserEmail

    belongs_to :user

### UserPhone

    belongs_to :user

### AdminUser

    has_many :created_capsules

Configurar explicitamente a classe e a foreign key
quando necessário.

### Capsule

    belongs_to :created_by_admin

Configurar explicitamente a associação para
AdminUser.

Os nomes dos relacionamentos poderão ser
ajustados às convenções existentes, desde
que as responsabilidades sejam preservadas.

## 16. Integridade referencial

Criar foreign keys reais no PostgreSQL.

Garantir:

- E-mails não associados a usuários inexistentes.
- Telefones não associados a usuários inexistentes.
- Cápsulas não associadas a administradores inexistentes.
- Compatibilidade dos tipos UUID.
- Ausência de registros órfãos.
- Restrições aplicadas independentemente da aplicação.

Não depender exclusivamente de validates_presence_of
ou validações equivalentes.

Testar as constraints diretamente no PostgreSQL.

## 17. Exclusão e proteção dos relacionamentos

Não configurar exclusões automáticas em cascata
para as novas entidades comerciais.

Evitar:

- dependent: :destroy.
- dependent: :delete_all.
- ON DELETE CASCADE.

Utilizar restrições de integridade que impeçam
a exclusão de registros referenciados.

Quando necessário, utilizar comportamentos
Active Record compatíveis com essa restrição.

Não implementar exclusão de contas.

Não implementar exclusão de cápsulas.

Não implementar soft delete genérico.

Não implementar anonimização automática.

Não criar endpoints ou tarefas operacionais
de exclusão.

A ausência de exclusão em cascata não deverá ser
apresentada como uma política completa de retenção
ou garantia contra exclusão por operadores
privilegiados do PostgreSQL.

As futuras políticas deverão respeitar as regras
de negócio e as obrigações legais aplicáveis.

## 18. Índices

Criar os índices necessários para:

- Chaves primárias.
- Foreign keys.
- Busca futura por e-mail normalizado.
- Associação de contatos a usuários.
- Associação de cápsulas a administradores.
- Unicidade dos e-mails de clientes.
- Unicidade dos e-mails administrativos.
- Unicidade de user_id em user_phones.

Analisar a utilidade de índice em opening_date
para futuras consultas do catálogo e agendamento.

Não criar índices sem justificativa concreta.

Não criar índices redundantes.

Documentar quais índices garantem integridade
e quais atendem necessidades de consulta.

Não implementar índices de domínios ainda
inexistentes.

## 19. Constraints

Utilizar constraints apropriadas no PostgreSQL
para regras estruturais já definidas.

Contemplar:

- NOT NULL.
- Foreign keys.
- Unicidade.
- Valores não vazios, quando apropriado.
- Limites de tamanho, quando definidos.
- Formatos estruturais essenciais.

Não utilizar constraints que dependam de
decisões comerciais ainda pendentes.

Não implementar verificações temporais com
comportamento incompatível com a passagem
do tempo.

Não tentar impor quantidade mínima de e-mails
verificados por meio de CHECK simples entre tabelas.

Registrar as regras que futuramente exigirão:

- Transações.
- Bloqueios.
- Constraints adicionais.
- Coordenação entre registros.
- Validação de transições de estado.

## 20. Estados e ciclos de vida

Documentar conceitualmente os futuros ciclos
de vida de:

- Contas de clientes.
- Contas administrativas.
- Cápsulas.
- Depósitos.
- Pagamentos.
- Objetos armazenados.
- Réplicas.
- Notificações.

Não implementar enums definitivos neste RF
para esses ciclos de vida.

Distinguir conceitualmente:

- Estado cadastral.
- Estado de autenticação.
- Estado de publicação.
- Estado de processamento.
- Estado de pagamento.
- Estado de preservação.
- Estado de abertura.
- Estado de disponibilidade.
- Estado de exclusão.

Evitar que um único campo status seja utilizado
futuramente para representar responsabilidades
independentes.

Registrar PD-18 como dependência da definição
definitiva das transições de publicação.

## 21. Modelagem conceitual de depósitos

Não criar a tabela deposits neste RF.

Documentar como entidade futura responsável por:

- Identidade permanente.
- Titularidade.
- Associação à cápsula.
- Identificação do conteúdo.
- Relação com pagamento.
- Preservação.
- Abertura.
- Expiração.
- Prorrogação.
- Exclusão autorizada.

Preservar a regra de que um usuário pode possuir
múltiplos depósitos em uma mesma cápsula.

Não estabelecer unicidade entre user_id e
capsule_id que impeça múltiplos depósitos.

Não armazenar vídeos diretamente no banco.

O título será opcional e poderá ser visível
antes da abertura.

A mensagem será opcional e protegida até
a abertura.

Não definir a estrutura definitiva das tabelas
de mídia, mensagens ou depósitos neste RF.

## 22. Modelagem conceitual criptográfica

Não criar tabelas criptográficas neste RF.

Documentar que os registros futuros deverão
preservar historicamente:

- Ambiente.
- UUID da cápsula.
- Master ID.
- Salt original.
- Versão do formato de parâmetros.
- Versão criptográfica.
- Geração da chave.

Os parâmetros deverão respeitar o perfil
de desenvolvimento documentado.

Preservar a possibilidade de recuperação
determinística da Capsule Key.

Não confundir:

- Identificador de geração.
- Versão criptográfica.
- Versão do envelope.
- Versão comercial da aplicação.

Não armazenar a MASTER.

Não armazenar Capsule Keys em texto puro.

Não selecionar tecnologia definitiva de cofre.

Não implementar:

- Derivação HKDF.
- AES-GCM.
- Gerenciamento de nonces.
- Reserva de nonces.
- Rotação de chaves.
- Provisionamento.
- Exportação operacional de chaves.

Preservar PD-08, PD-09 e PD-21.

## 23. Modelagem conceitual de armazenamento

Não criar tabelas de objetos ou réplicas neste RF.

Documentar a futura separação entre:

### Objeto lógico

Identidade permanente do conteúdo armazenado.

### Réplica física

Localização de uma cópia do objeto em um
storage específico.

A modelagem futura deverá considerar:

- UUID do objeto.
- Associação ao depósito.
- Finalidade do objeto.
- Tamanho.
- SHA-256 esperado.
- Versões criptográficas.
- Geração histórica da chave.
- Identificador lógico do storage.
- Bucket.
- Object key.
- Version ID, quando aplicável.
- Estado de preservação.
- Última verificação de integridade.
- Resultado incerto de gravação.
- Estado de recuperação.

Não tratar a lista como schema aprovado.

Não fixar a quantidade definitiva de réplicas.

Não selecionar fornecedores de produção.

Não utilizar ETag como substituto do SHA-256.

Documentar que as futuras réplicas deverão
preservar os mesmos bytes do envelope cifrado.

Não implementar redundância neste RF.

## 24. Modelagem conceitual de pagamentos

Não criar tabelas financeiras neste requisito.

Documentar a necessidade futura de representar:

- Preço contratado.
- Identidade da transação.
- Meio de pagamento.
- Estado de pagamento.
- Confirmação confiável.
- Eventos externos.
- Idempotência.
- Conciliação.
- Reembolso.
- Chargeback.

Preservar as decisões:

- Pagamento único por depósito.
- Preço definido pela administração por cápsula.
- PIX e cartão de crédito.
- Ausência de assinatura.

Não selecionar gateway.

Não definir parcelamento.

Não implementar webhooks.

Não estabelecer regras definitivas de reembolso
ou cancelamento.

Preservar PD-02 e PD-03.

## 25. Modelagem conceitual de auditoria

Documentar a necessidade futura de registrar
operações sensíveis.

Considerar:

- Identidade do responsável.
- Tipo de operação.
- Identidade do recurso afetado.
- Instante UTC.
- Identificador de correlação.
- Resultado.
- Motivo, quando necessário.
- Referências técnicas seguras.

Não criar uma tabela genérica de auditoria
sem definir seus requisitos operacionais.

Não armazenar dumps completos de objetos
contendo dados pessoais.

Não armazenar segredos criptográficos.

Não registrar senhas, tokens ou códigos
de recuperação.

Não implementar auditoria comercial neste RF.

## 26. Escalabilidade e concorrência

Preservar a arquitetura stateless do RF001.

As validações de integridade deverão funcionar
com múltiplas instâncias Rails utilizando
o mesmo PostgreSQL.

Não implementar unicidade utilizando apenas:

- Consultas anteriores à inserção.
- Variáveis em memória.
- Locks locais de processo.
- Mutex exclusivo de uma instância.

Utilizar índices únicos e constraints reais
para invariantes estruturais.

Validar concorrência na criação de e-mails
normalizados equivalentes.

Demonstrar que a concorrência não permite
duplicar um endereço de e-mail reservado
no banco.

Documentar que operações futuras envolvendo
múltiplos registros precisarão de estratégias
transacionais específicas.

Não implementar locks distribuídos genéricos.

## 27. Migrations

Criar migrations incrementais utilizando
as convenções Rails.

Garantir:

- Ordem correta de criação das tabelas.
- Tipos UUID compatíveis.
- Foreign keys.
- Índices.
- Constraints.
- Reversibilidade, quando aplicável.
- Atualização do schema.rb.

Não modificar migrations já aplicadas
dos RFs anteriores.

Não remover tabelas técnicas.

Não utilizar db:reset como procedimento
normal de implantação.

Não executar migrations automaticamente
em todas as instâncias da API.

Executar migrations pelo procedimento
controlado estabelecido no RF001.

Validar em ambiente descartável:

1. Preparação de banco novo.
2. Aplicação do schema anterior.
3. Migração incremental para o RF004.
4. Preservação das tabelas técnicas.
5. Rollback das novas migrations.
6. Reaplicação das migrations.

O rollback deverá ser testado exclusivamente
em banco descartável, sem dados reais.

Documentar que rollback destrutivo de tabelas
pode causar perda dos respectivos dados.

Não executar rollback destrutivo em ambiente
compartilhado ou de produção.

## 28. Models Active Record

Criar:

    app/models/user.rb
    app/models/user_email.rb
    app/models/user_phone.rb
    app/models/admin_user.rb
    app/models/capsule.rb

Implementar somente:

- Relacionamentos.
- Validações estruturais.
- Normalização de campos.
- Regras locais já definidas.
- Comportamentos necessários à integridade.

Evitar:

- Callbacks com efeitos externos.
- Chamadas a serviços de pagamento.
- Envio de notificações.
- Chamadas aos storages.
- Geração de chaves.
- Criptografia de conteúdo.
- Jobs automáticos.
- Regras comerciais incompletas.
- Métodos de publicação.
- Métodos de autenticação.
- Métodos de alteração sensível de contatos.

Não utilizar models excessivamente complexos.

Não criar service objects sem necessidade.

## 29. Seeds e dados de teste

Não criar dados reais.

Não adicionar administradores com credenciais
padrão.

Não adicionar usuários reais.

Não criar cápsulas comerciais automaticamente.

Caso sejam necessários dados sintéticos
para validação:

- Utilizar exclusivamente o ambiente de teste.
- Utilizar endereços de e-mail fictícios.
- Utilizar contatos sintéticos.
- Utilizar UUIDs apropriados.
- Garantir isolamento entre testes.

Não introduzir dependências como FactoryBot
ou Faker sem necessidade justificada.

Utilizar os mecanismos de teste existentes
quando suficientes.

Não adicionar seeds de produção.

## 30. Segurança e privacidade

Aplicar minimização de dados.

Não registrar informações pessoais
desnecessariamente.

Revisar a filtragem existente de logs.

Evitar exposição acidental de:

- Endereços de e-mail.
- Números de telefone.
- Dados cadastrais completos.
- Informações administrativas.

Não adicionar serializadores públicos
neste requisito.

Não disponibilizar consultas comerciais
pela interface HTTP.

Não criar mecanismos de exportação de dados.

Não expor registros administrativos
ao processo público por novos endpoints.

Não implementar autenticação ou autorização.

Não tratar a existência de constraints como
substituto dos futuros controles de acesso.

## 31. Testes automatizados

Utilizar RSpec.

Os testes padrão não deverão depender
do SeaweedFS.

Implementar testes para as novas entidades.

### 31.1 User

- Geração de UUID.
- Criação de usuário válido.
- Rejeição de nome ausente.
- Rejeição de nome vazio.
- Rejeição de nome somente com espaços.
- Relacionamentos com contatos.
- Possibilidade de cadastro estrutural incompleto.
- Declaração de maioridade opcional nesta etapa.
- Permanência da identidade após alteração do nome.

### 31.2 UserEmail

- Associação obrigatória ao usuário.
- Normalização de e-mail.
- Validação estrutural.
- Unicidade global.
- Unicidade insensível à caixa.
- Preservação de pontos e sinais de mais.
- Possibilidade de verified_at nulo.
- Rejeição de relacionamento inexistente.
- Validação de concorrência.
- Proteção pelo índice único no PostgreSQL.

### 31.3 UserPhone

- Associação obrigatória ao usuário.
- Representação textual do telefone.
- Validação estrutural internacional.
- Preservação do prefixo internacional.
- Possibilidade de verified_at nulo.
- Rejeição de segundo registro corrente
  para o mesmo usuário.
- Rejeição de relacionamento inexistente.

### 31.4 AdminUser

- Geração de UUID.
- Criação válida.
- Validação de nome.
- Normalização de e-mail.
- Unicidade administrativa.
- Independência em relação a users.
- Relacionamento com cápsulas criadas.

### 31.5 Capsule

- Geração de UUID v4.
- Associação administrativa obrigatória.
- Criação válida.
- Validação de nome.
- Descrição opcional.
- Data de abertura opcional.
- Preservação da data como tipo Date.
- Rejeição de administrador inexistente.
- Permanência da identidade após alteração do nome.

### 31.6 Integridade referencial

- Foreign keys existentes.
- Tipos de foreign keys compatíveis.
- Rejeição de registros órfãos.
- Rejeição de exclusão de usuários referenciados.
- Rejeição de exclusão de administradores
  referenciados.
- Ausência de exclusão em cascata.

### 31.7 Constraints

Validar diretamente no PostgreSQL:

- NOT NULL.
- Unicidade.
- Foreign keys.
- Constraints estruturais implementadas.

Os testes deverão demonstrar que as garantias
continuam válidas quando as validações do
Active Record são contornadas.

### 31.8 Migrations

- Criação em banco novo.
- Migração a partir do estado anterior.
- Preservação do Solid Queue.
- Rollback em ambiente descartável.
- Reaplicação das migrations.

### 31.9 Segurança

- Ausência de novos endpoints comerciais.
- Ausência de endpoints administrativos.
- Ausência de credenciais padrão.
- Ausência de campos contendo MASTER.
- Ausência de campos contendo Capsule Keys.
- Ausência de dados pessoais reais nos testes.

Não criar testes que apenas reproduzam
a implementação sem validar comportamento.

## 32. Organização dos testes

Estrutura de referência:

    spec/models/user_spec.rb
    spec/models/user_email_spec.rb
    spec/models/user_phone_spec.rb
    spec/models/admin_user_spec.rb
    spec/models/capsule_spec.rb
    spec/database/

Adaptar à organização real do projeto.

Os testes unitários e testes de integridade
pertinentes deverão integrar a suíte padrão.

Testes específicos de migrations poderão
possuir execução seletiva documentada,
desde que sejam executados nesta entrega.

Não introduzir um novo framework de testes.

## 33. Validação de escalabilidade

Validar a integridade do PostgreSQL com:

- Duas instâncias da API.
- Banco compartilhado.
- Processos independentes.

Executar inserções concorrentes utilizando
e-mails sintéticos equivalentes após normalização.

Confirmar que somente um registro conflitante
seja efetivamente persistido.

Demonstrar que as restrições são aplicadas
pelo PostgreSQL e não por estado local
de uma instância.

Utilizar runners ou testes internos.

Não criar endpoints para validação.

Não exigir SeaweedFS para essa verificação.

Não realizar benchmark.

## 34. Documentação do banco de dados

Utilizar obrigatoriamente a skill existente
de documentação do banco.

A documentação deverá refletir o schema
efetivamente implementado.

### 34.1 DATA_MODEL.md

Criar:

    docs/database/DATA_MODEL.md

Documentar:

- Visão global dos domínios.
- Entidades previstas.
- Entidades implementadas.
- Relacionamentos conceituais.
- Relacionamentos efetivos.
- Dependências entre domínios.
- Estratégia de implementação incremental.
- Decisões aprovadas.
- Propostas técnicas.
- Pendências.

Não misturar tabelas futuras com tabelas
efetivamente existentes sem identificação.

### 34.2 SCHEMA.md

Atualizar:

    docs/database/SCHEMA.md

Documentar, para cada tabela implementada:

- Nome.
- Finalidade.
- Campos.
- Tipos.
- Nulabilidade.
- Valores padrão.
- Chave primária.
- Foreign keys.
- Índices.
- Constraints.
- Relacionamentos.
- Regras estruturais.
- Limitações.

Preservar a documentação das tabelas técnicas
do Solid Queue.

### 34.3 ERD.md

Criar:

    docs/database/ERD.md

Incluir dois diagramas Mermaid separados.

#### Diagrama físico atual

Representar somente:

- Tabelas comerciais efetivamente implementadas.
- Relacionamentos reais.
- Cardinalidades reais.
- Chaves primárias.
- Foreign keys.

As tabelas técnicas poderão ser documentadas
em diagrama próprio ou referência separada.

#### Diagrama conceitual futuro

Representar os domínios previstos.

Identificar claramente que as entidades
futuras ainda não foram implementadas.

Não apresentar cardinalidades indefinidas
como decisões definitivas.

Não inventar campos ou constraints aprovados.

### 34.4 README.md do banco

Atualizar:

    docs/database/README.md

Documentar:

- Organização da documentação.
- Convenções utilizadas.
- Estratégia de migrations.
- Identificadores UUID.
- Integridade referencial.
- Normalização.
- Índices.
- Constraints.
- Procedimentos de testes.
- Limitações atuais.

### 34.5 Dicionário de dados

Caso a skill existente determine um arquivo
específico de dicionário de dados, utilizá-lo.

Não duplicar integralmente as mesmas informações
em vários documentos.

Definir uma fonte de verdade documental
para cada responsabilidade.

## 35. ADR

Criar o próximo ADR disponível.

Título de referência:

    ADR-004 — Modelagem inicial do banco de dados

Registrar:

- Uso de UUID.
- Separação dos clientes e administradores.
- Modelagem relacional dos contatos.
- Normalização de e-mails.
- Unicidade garantida pelo PostgreSQL.
- Utilização de foreign keys.
- Ausência de exclusão em cascata.
- Modelagem inicial da cápsula.
- Utilização de Date para abertura comercial.
- Implementação incremental dos domínios.
- Alternativas avaliadas.
- Consequências.
- Limitações.
- Questões pendentes.

Registrar que as tabelas implementadas são
fundações estruturais e não fluxos completos
de cadastro, autenticação ou publicação.

Não ratificar decisões ainda pendentes.

## 36. Documentação geral

Atualizar README.md com as informações
necessárias à nova modelagem.

Atualizar SCALABILITY.md somente quando
houver alteração relevante.

Revisar AGENTS.md.

Não duplicar instruções já existentes.

Preservar os documentos oficiais do projeto.

Não modificar unilateralmente:

- BUSINESS_RULES.md.
- ARCHITECTURE.md oficial.
- SECURITY.md.
- PENDING_DECISIONS.md.
- ROADMAP.md oficial.

Registrar propostas e divergências no ADR
e no relatório do requisito.

Não alterar OpenAPI porque nenhuma rota
pública será criada.

Validar o contrato OpenAPI existente.

Atualizar CHANGELOG.md para a versão
de referência 0.4.0, conforme a estratégia
de versionamento existente.

## 37. Integração contínua

Preservar o workflow principal.

Garantir que os novos testes pertinentes
sejam executados na CI padrão.

A execução deverá:

- Preparar banco exclusivo de testes.
- Aplicar o schema necessário.
- Executar RSpec.
- Executar RuboCop.
- Executar verificações de segurança pertinentes.

Não tornar SeaweedFS obrigatório para
testes de modelagem do banco.

Não alterar o workflow de storage sem
necessidade diretamente relacionada.

Não realizar deploy.

Distinguir validações locais de validações
na infraestrutura hospedada.

## 38. Qualidade e regressão

Executar:

- RSpec.
- RuboCop.
- Brakeman.
- Validação das migrations.
- Validação das constraints.
- Validação do schema.
- Validação do OpenAPI.
- Verificação dos health checks existentes.

Executar Bundler Audit quando houver alteração
de dependências ou quando exigido pelo
workflow existente.

Preservar a suíte padrão do RF003.

Não exigir a execução integral dos testes
reais de SeaweedFS quando não houver mudança
relacionada ao armazenamento.

Registrar os testes executados e não executados.

Não declarar testes não executados como
aprovados.

Não desabilitar verificações para obter
resultados favoráveis.

## 39. Restrições de escopo

Não implementar:

- Endpoints comerciais.
- Cadastro público funcional.
- Login.
- Logout.
- Autenticação.
- Autorização.
- Senhas.
- JWT.
- Sessões.
- Tokens.
- TOTP.
- Códigos de recuperação.
- Verificação de e-mails.
- Verificação de WhatsApp.
- Integrações externas.
- Papéis administrativos definitivos.
- Publicação de cápsulas.
- Suspensão de vendas.
- Cadastro de depósitos.
- Tabelas de depósitos.
- Tabelas financeiras.
- Pagamentos.
- Webhooks.
- Upload de vídeos.
- Processamento de mídia.
- Tabelas de objetos.
- Tabelas de réplicas.
- Redundância automática.
- Criptografia AES-GCM.
- HKDF.
- Tabelas de chaves.
- Cofre de chaves.
- Gerenciamento de nonces.
- Abertura automática.
- Prorrogação.
- Exclusão de conteúdo.
- Exclusão de contas.
- Notificações.
- Tabelas de auditoria comercial.
- Backup automatizado.
- PITR.
- Disaster Recovery.
- Infraestrutura de staging.
- Infraestrutura de produção.

Não implementar soluções provisórias desses
domínios sem autorização.

Não resolver unilateralmente decisões
registradas como pendentes.

## 40. Critérios de aceitação

O RF004 será considerado concluído quando:

- [ ] A modelagem conceitual global estiver documentada.
- [ ] As entidades implementadas estiverem diferenciadas
      das entidades futuras.
- [ ] A tabela users estiver implementada.
- [ ] A tabela user_emails estiver implementada.
- [ ] A tabela user_phones estiver implementada.
- [ ] A tabela admin_users estiver implementada.
- [ ] A tabela capsules estiver implementada.
- [ ] As novas chaves primárias utilizarem UUID.
- [ ] Os relacionamentos estiverem implementados.
- [ ] As foreign keys estiverem configuradas.
- [ ] Os índices estiverem configurados.
- [ ] As constraints estiverem configuradas.
- [ ] A unicidade dos e-mails estiver protegida pelo banco.
- [ ] A concorrência de inserções estiver validada.
- [ ] Clientes e administradores estiverem separados.
- [ ] A ausência de exclusão em cascata estiver validada.
- [ ] As migrations forem incrementais.
- [ ] As tabelas técnicas forem preservadas.
- [ ] O rollback tiver sido validado em banco descartável.
- [ ] O schema.rb estiver atualizado.
- [ ] Os models Active Record estiverem implementados.
- [ ] Os testes automatizados estiverem aprovados.
- [ ] O RuboCop estiver aprovado.
- [ ] As verificações pertinentes de segurança tiverem
      sido executadas.
- [ ] Os health checks existentes permanecerem operacionais.
- [ ] A infraestrutura dos RFs anteriores estiver preservada.
- [ ] A suíte padrão funcionar sem SeaweedFS.
- [ ] A documentação do banco estiver atualizada.
- [ ] O DATA_MODEL.md estiver criado.
- [ ] O ERD.md estiver criado.
- [ ] O ADR estiver registrado.
- [ ] O CHANGELOG estiver atualizado.
- [ ] As decisões pendentes estiverem identificadas.
- [ ] Nenhuma tabela comercial fora do escopo tiver
      sido implementada.
- [ ] Nenhum endpoint comercial tiver sido criado.
- [ ] Nenhuma credencial real ou padrão tiver sido criada.

## 41. Relatório de implementação

Criar:

    docs/rf/RF004.md

O relatório deverá conter:

1. Resumo da implementação.
2. Modelagem conceitual elaborada.
3. Tabelas efetivamente criadas.
4. Models implementados.
5. Campos e tipos utilizados.
6. Relacionamentos.
7. Foreign keys.
8. Índices.
9. Constraints.
10. Estratégia de UUID.
11. Política de normalização.
12. Estratégia de integridade referencial.
13. Estratégia de concorrência.
14. Migrations criadas.
15. Resultado da migração incremental.
16. Resultado do rollback descartável.
17. Resultado da reaplicação das migrations.
18. Arquivos criados.
19. Arquivos modificados.
20. Dependências adicionadas, se houver.
21. Resultados dos testes automatizados.
22. Resultados dos testes de constraints.
23. Resultados dos testes de concorrência.
24. Resultados da regressão.
25. Resultado do RuboCop.
26. Resultado das verificações de segurança.
27. Documentação atualizada.
28. Decisões técnicas tomadas.
29. Limitações identificadas.
30. Testes não executados e justificativas.
31. Pendências e conflitos documentais.
32. Checklist dos critérios de aceitação.

Identificar claramente qualquer diferença
entre a modelagem proposta neste requisito
e a implementação efetivamente realizada.

Não registrar informações pessoais ou segredos.

Não ocultar limitações, falhas ou bloqueios.

Não iniciar automaticamente o RF005.

## 42. Resultado esperado

Ao concluir o RF004, a Capsule API deverá possuir
uma modelagem conceitual global documentada e
uma fundação relacional funcional dos domínios
de usuários, contatos, administração e cápsulas.

O PostgreSQL deverá garantir a integridade
estrutural dos novos registros.

A modelagem deverá permanecer compatível com
múltiplas instâncias da aplicação e evolução
incremental dos domínios.

As decisões comerciais e operacionais ainda
pendentes deverão permanecer abertas.

O projeto deverá estar preparado para receber
a fundação de autenticação e segurança no RF005.