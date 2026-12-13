# RF006 — Cadastro de clientes e gerenciamento inicial de contatos

## 1. Identificação

- Projeto: Capsule API
- Repositório: capsule-api
- Requisito: RF006
- Título: Cadastro de clientes e gerenciamento inicial de contatos
- Dependências: RF001 a RF005
- Versão de referência: 0.6.0
- Ambiente de implementação e validação: DEV

## 2. Objetivo

Implementar o fluxo inicial de cadastro de clientes
da Capsule API, permitindo:

- Criação da identidade permanente do cliente.
- Cadastro do nome.
- Configuração de senha.
- Declaração de maioridade.
- Cadastro de dois a cinco e-mails.
- Cadastro de um número de WhatsApp.
- Continuidade segura do cadastro.
- Consulta do próprio cadastro pendente.
- Correção de contatos ainda não verificados.
- Controle contra tentativas abusivas.
- Preparação para a verificação de contatos.

A criação da conta não deverá conceder automaticamente
uma sessão normal de autenticação.

A conta deverá permanecer pendente de verificação.

Não implementar envio de códigos ou verificação
efetiva de contatos neste requisito.

## 3. Documentação de referência

Consultar as seções pertinentes de:

- AGENTS.md.
- README.md.
- docs/project/PROJECT_SPECIFICATION.md.
- docs/project/ARCHITECTURE.md.
- docs/project/BUSINESS_RULES.md.
- docs/project/SECURITY.md.
- docs/project/PENDING_DECISIONS.md.
- docs/database/SCHEMA.md.
- docs/database/DATA_MODEL.md.
- docs/database/ERD.md.
- docs/security/AUTHENTICATION.md.
- docs/operations/AUTHENTICATION_DEV.md.
- docs/architecture/SCALABILITY.md.
- docs/api/openapi.yaml.
- docs/rf/RF004.md.
- docs/rf/RF005.md.

Observar especialmente:

- RN-013: maioridade.
- RN-014: requisitos cadastrais.
- RN-015: autenticação e recuperação.
- RN-016: alterações de contatos.
- RN-026: privacidade.
- RN-027: minimização de dados.
- RN-028: direitos dos titulares.
- PD-04: fornecedores de comunicação.
- PD-07: jurídico e LGPD.
- PD-16: decisões relacionadas às contas.
- PD-17: notificações.

Utilizar obrigatoriamente:

    .agents/skills/database-documentation/SKILL.md
    .agents/skills/api-documentation/SKILL.md

Não utilizar a skill crypto-integration neste RF,
salvo necessidade concreta relacionada aos contratos
criptográficos das cápsulas.

Não modificar unilateralmente decisões oficiais.

## 4. Preservação dos requisitos anteriores

Preservar:

- Rails API Only.
- PostgreSQL.
- Puma.
- Solid Queue.
- Docker Compose.
- Escalabilidade horizontal.
- Isolamento dos ambientes.
- Infraestrutura SeaweedFS DEV.
- Camada Storage.
- Modelagem inicial do RF004.
- Autenticação pública do RF005.
- Política de senhas existente.
- Normalização de e-mails.
- Sessões persistentes.
- Proteção CSRF.
- Política CORS.
- Controle de tentativas.
- Revogação de sessões.
- Separação entre clientes e administradores.
- Health checks existentes.
- Testes automatizados anteriores.

Não exigir SeaweedFS para o cadastro de clientes.

Não atualizar dependências sem necessidade técnica.

## 5. Estratégia geral de cadastro

O cadastro deverá representar a criação da identidade
permanente do cliente.

Utilizar as tabelas existentes:

- users.
- user_emails.
- user_phones.

Não criar uma tabela paralela de usuários temporários.

A identidade UUID criada durante o cadastro deverá
permanecer a mesma após a futura ativação da conta.

Não utilizar e-mail ou WhatsApp como chave primária.

Não criar contas parcialmente persistidas devido
a falhas durante a solicitação inicial.

A criação do usuário, da credencial e dos contatos
deverá ocorrer em uma única transação PostgreSQL.

## 6. Estado do cadastro

Adicionar em users um mecanismo explícito para
representar o ciclo inicial de cadastro.

Estrutura de referência:

| Campo | Tipo | Obrigatório |
| --- | --- | --- |
| registration_status | String | Sim |
| registration_started_at | Datetime | Não |
| registration_completed_at | Datetime | Não |

Estados de referência:

- incomplete.
- pending_verification.

O estado incomplete representa registros estruturais
existentes que ainda não passaram pelo fluxo completo
de cadastro inicial.

O estado pending_verification representa registros
que possuem os dados cadastrais iniciais, mas ainda
dependem da verificação dos contatos.

Não implementar neste requisito uma transição
operacional pública para conta ativa.

Não criar um estado active utilizável apenas
para facilitar a implementação.

A definição definitiva da ativação será realizada
nos requisitos de verificação e segurança.

Caso seja necessário ajustar os nomes ou a estrutura
dos campos, justificar no ADR correspondente.

Não utilizar o estado cadastral para representar:

- Estado de pagamento.
- Estado de depósito.
- Estado de autenticação multifator.
- Estado de exclusão de conta.
- Estado de suspensão administrativa.

## 7. Compatibilidade com RF005

Revisar a política de elegibilidade existente.

Garantir que uma conta criada pelo RF006 não possa
receber sessão normal enquanto o cadastro estiver
pendente de conclusão.

A verificação dos contatos continua obrigatória.

Não criar uma rota alternativa capaz de contornar
a política de elegibilidade.

Os testes anteriores do RF005 deverão continuar
validando a autenticação de identidades sintéticas
elegíveis.

Caso seja necessário adaptar os dados de teste,
preservar a finalidade original de cada cenário.

Não introduzir:

- Bypass de autenticação.
- Exceções por endereço de e-mail.
- Usuários especiais de desenvolvimento.
- Flags que ignorem verificações de segurança.
- Ativação automática baseada apenas em RAILS_ENV.

Não alterar automaticamente o estado ou a
elegibilidade de registros existentes durante
a migration.

Documentar explicitamente como a fundação do RF005
continuará sendo testada enquanto a ativação pública
definitiva ainda não estiver disponível.

Nenhum registro criado pelo novo endpoint poderá
obter sessão normal por estar apenas cadastrado.

## 8. Dados obrigatórios do cadastro

O cadastro inicial deverá receber:

- Nome.
- Senha.
- Declaração explícita de maioridade.
- Lista de e-mails.
- Número de WhatsApp.

Não solicitar:

- CPF.
- RG.
- Endereço residencial.
- Geolocalização.
- Biometria.
- Dados bancários.
- Dados de cartão.
- Data de nascimento obrigatória.
- Documentos de identidade.
- Informações publicitárias.

Preservar as diretrizes de minimização de dados.

Não criar campos sem finalidade concreta.

## 9. Nome do cliente

Reutilizar as validações existentes em User.

Garantir:

- Nome obrigatório.
- Limite existente de 150 caracteres.
- Rejeição de valores vazios.
- Rejeição de valores compostos somente por espaços.
- Compatibilidade com caracteres Unicode válidos.

Não exigir formato arbitrário de nome completo
baseado em quantidade de palavras.

Não impedir nomes legítimos por regras culturais
ou linguísticas não aprovadas.

O nome não deverá ser utilizado como credencial.

Não implementar alteração de nome após conclusão
do cadastro neste requisito.

## 10. Senha

Reutilizar integralmente a política do RF005:

- BCrypt.
- Mínimo de 15 caracteres.
- Máximo de 72 bytes UTF-8.
- Rejeição de NUL.
- Preservação de espaços.
- Rejeição de truncamento.
- Custo BCrypt conforme configuração existente.

Não criar uma segunda política de senhas.

Não armazenar senha em texto puro.

Não registrar senhas em logs.

Não retornar senha ou password_digest
nas respostas HTTP.

Aplicar controles contra abuso antes de executar
operações BCrypt dispendiosas.

Não permitir que o cliente forneça password_digest
diretamente.

A confirmação de senha poderá ser realizada pelo
frontend futuramente, sem necessidade de persistir
um campo adicional.

Não implementar alteração ou recuperação
de senha neste requisito.

## 11. Declaração de maioridade

Exigir confirmação explícita da declaração
de maioridade durante o cadastro inicial.

Parâmetro de referência:

    adult_declared: true

Aceitar somente valor booleano verdadeiro.

Não considerar como confirmação:

- Campo ausente.
- false.
- null.
- String "true".
- Número 1.

Registrar adult_declared_at utilizando horário
confiável do servidor.

Não aceitar timestamp de declaração fornecido
pelo cliente.

Não permitir cadastro quando a declaração
não estiver presente.

O registro representa autodeclaração.

Não afirmar que a idade foi verificada
documentalmente.

Não implementar integração com serviços
de verificação de idade.

Preservar PD-07 e PD-16.

A adequação jurídica definitiva do mecanismo
permanece pendente.

## 12. Termos e aceites

A RN-014 exige os aceites aplicáveis ao cadastro.

Entretanto, os documentos jurídicos definitivos
ainda dependem de PD-07.

Neste requisito:

- Não inventar termos de uso.
- Não inventar política de privacidade.
- Não inventar consentimentos jurídicos.
- Não registrar aceites fictícios como válidos.
- Não presumir consentimento geral do cliente.
- Não declarar a conta pronta para comercialização.

Documentar a futura necessidade de registrar:

- Identificador do documento aceito.
- Versão do documento.
- Instante do aceite.
- Identidade responsável.
- Evidência adequada ao requisito jurídico.

Não criar tabelas definitivas de aceites
sem definição documental correspondente.

A ativação comercial deverá permanecer bloqueada
até a implementação dos aceites aplicáveis.

## 13. Cadastro dos e-mails

Exigir uma lista contendo entre dois e cinco
endereços de e-mail no cadastro inicial.

Todos os endereços deverão ser:

- Estruturalmente válidos.
- Distintos após normalização.
- Compatíveis com a política existente.
- Associados ao mesmo usuário.
- Inicialmente não verificados.

Reutilizar a normalização do RF004.

Preservar:

- Pontos.
- Sufixos com sinal de mais.
- Política de caixa ASCII.
- Limite de 254 caracteres.
- Limite de 64 bytes para parte local.

Não aplicar regras específicas de provedores.

Não exigir que os e-mails pertençam
a fornecedores diferentes.

Não selecionar automaticamente um e-mail principal.

Não consultar serviços externos de validação.

Não enviar mensagens neste requisito.

Todos os contatos criados deverão possuir:

    verified_at = null

Não aceitar valores de verified_at
fornecidos pelo cliente.

## 14. Unicidade e reserva de e-mails

Preservar o índice único global existente
em user_emails.

Garantir que um e-mail não seja associado
simultaneamente a múltiplas contas de clientes.

A criação concorrente deverá ser arbitrada
pelo PostgreSQL.

Não depender exclusivamente de consultas
anteriores à inserção.

Não remover o contato de outra conta
para concluir um novo cadastro.

Não transferir automaticamente endereços
entre usuários.

Reconhecer que reservar endereços ainda
não verificados cria risco de:

- Cadastros abandonados.
- Reserva indevida de e-mails de terceiros.
- Bloqueio temporário de novos cadastros.
- Acúmulo de identidades incompletas.

Neste RF, manter a reserva como consequência
da unicidade global existente, exclusivamente
no perfil controlado DEV.

Não expor esse mecanismo à internet pública
ou a clientes reais.

Não implementar liberação automática,
transferência ou exclusão de contatos pertencentes
a outras contas.

Documentar a necessidade de definir uma política
de reserva, expiração e recuperação de e-mails
não verificados antes da disponibilização pública.

Essa pendência deverá ser tratada em conjunto
com o RF007 e PD-16.

## 15. Cadastro do WhatsApp

Exigir um número de WhatsApp no cadastro inicial.

Reutilizar a modelagem existente em user_phones.

O número deverá possuir formato internacional
compatível com E.164.

Exemplo sintético:

    +5511000000000

Garantir:

- Representação textual.
- Prefixo internacional.
- Limite estrutural de 15 dígitos.
- Um contato corrente por usuário.

Não afirmar que a validação estrutural confirma
a existência do número ou seu uso no WhatsApp.

Não integrar serviços externos.

Não enviar códigos.

Não implementar validação por SMS.

Não impor unicidade global do telefone.

A política de compartilhamento de números entre
contas permanece pendente.

O contato deverá ser criado com:

    verified_at = null

## 16. Criação transacional da conta

Implementar um serviço responsável pelo cadastro.

Estrutura de referência:

    app/services/registration/create_account.rb

Responsabilidades:

1. Validar a entrada.
2. Normalizar os e-mails.
3. Validar a quantidade de contatos.
4. Identificar duplicidades internas.
5. Aplicar a política de senha existente.
6. Aplicar os controles contra abuso.
7. Iniciar transação.
8. Criar a identidade do cliente.
9. Configurar a credencial.
10. Registrar declaração de maioridade.
11. Criar os contatos não verificados.
12. Registrar o estado cadastral.
13. Criar a sessão restrita.
14. Confirmar a transação.
15. Emitir os cookies somente após sucesso.

Caso qualquer etapa de persistência falhe,
a transação deverá ser revertida.

Não deixar:

- Usuários sem os contatos iniciais exigidos.
- E-mails órfãos.
- Telefones órfãos.
- Sessões associadas a cadastro não confirmado.
- Credenciais parcialmente configuradas.

Os contadores de rate limiting poderão permanecer
registrados independentemente do rollback cadastral.

Não executar chamadas externas dentro
da transação.

Não adicionar jobs de comunicação neste RF.

## 17. Respostas e enumeração de contas

Não expor desnecessariamente a existência
de contas ou endereços cadastrados.

Conflitos com contatos pertencentes a outras contas
deverão produzir resposta genérica, sem indicar
qual endereço já está reservado.

Não retornar:

- UUID de outra conta.
- Nome de outro usuário.
- Estado cadastral de outra conta.
- Estado de verificação de terceiros.
- Qual e-mail provocou conflito de unicidade.

Reconhecer que a diferença entre sucesso
e conflito em um cadastro com unicidade global
pode permitir inferências sobre a existência
de um endereço.

Não alegar proteção absoluta contra enumeração.

A política definitiva de respostas deverá ser
reavaliada juntamente com a verificação de contatos
e a estratégia de reserva de e-mails.

Aplicar controles contra abuso aos endpoints
de cadastro.

## 18. Sessões restritas de cadastro

Implementar um mecanismo independente
de sessão de cadastro.

A sessão deverá permitir somente:

- Consultar o próprio cadastro pendente.
- Corrigir o próprio nome enquanto pendente,
  somente se essa operação for explicitamente
  incluída no contrato implementado.
- Corrigir e-mails ainda não verificados.
- Corrigir WhatsApp ainda não verificado.
- Encerrar a sessão restrita.

Para manter o escopo mínimo, a alteração de nome
não deverá ser disponibilizada por padrão.

A sessão não deverá permitir:

- Acesso a /auth/me.
- Participação em cápsulas.
- Criação de depósitos.
- Pagamentos.
- Acesso a vídeos.
- Acesso a mensagens.
- Acesso administrativo.
- Alteração de senha.
- Alteração de contatos verificados.
- Ativação da conta.
- Definição de verified_at.

Não reutilizar uma sessão normal do RF005
como sessão restrita.

Não adicionar permissões genéricas capazes
de transformar a sessão de cadastro em uma
sessão comercial.

## 19. Tabela registration_sessions

Criar tabela independente para persistir
as sessões restritas de cadastro.

Estrutura de referência:

| Campo | Tipo | Obrigatório |
| --- | --- | --- |
| id | UUID | Sim |
| user_id | UUID | Sim |
| token_digest | String | Sim |
| csrf_token_digest | String | Sim |
| created_at | Datetime | Sim |
| updated_at | Datetime | Sim |
| last_seen_at | Datetime | Sim |
| expires_at | Datetime | Sim |
| revoked_at | Datetime | Não |

Implementar:

- PK UUID v4.
- FK para users.
- Restrição de exclusão referencial.
- Índice único em token_digest.
- Índices por proprietário.
- Índices necessários para expiração e limpeza.
- Constraints de formato.
- Constraints temporais apropriadas.

Reutilizar mecanismos técnicos do RF005
quando possível.

Não criar uma tabela polimórfica de sessões.

Não armazenar:

- Token original.
- Senha.
- Conteúdo de cookies.
- Códigos de verificação.
- Informações pessoais desnecessárias.

## 20. Tokens de cadastro

Gerar tokens com CSPRNG.

Cada token deverá possuir pelo menos
256 bits de entropia.

Armazenar somente SHA-256 do token original.

Gerar token CSRF independente.

Garantir:

- Separação de finalidade.
- Independência das sessões normais.
- Ausência de dados pessoais no token.
- Ausência de tokens em URLs.
- Ausência de tokens nos logs.
- Ausência de tokens de sessão no JSON.

Um token válido de registration_sessions
não deverá autenticar endpoints normais.

Um token de user_sessions não deverá ser
aceito automaticamente como token de cadastro.

Nenhum desses tokens deverá ser aceito
no domínio administrativo.

## 21. Cookies de cadastro

Utilizar cookies próprios para a sessão restrita.

Preservar as diretrizes do RF005:

- HttpOnly para o token de sessão.
- SameSite=Lax.
- Host-only.
- Path apropriado.
- Secure obrigatório em HTTPS.
- Prefixo __Host- quando compatível.
- Expiração alinhada à sessão.

Utilizar nomes diferentes dos cookies
de autenticação normal.

Utilizar cookie CSRF independente.

O frontend deverá conseguir recuperar o
contexto CSRF de cadastro sem acessar
o token secreto da sessão.

Preservar a topologia de mesmo hostname
utilizada pelo RF005.

Permitir cookies sem Secure exclusivamente
no ambiente HTTP local autorizado.

Não implementar armazenamento de tokens
em localStorage ou sessionStorage.

## 22. Expiração da sessão de cadastro

Adotar como valores iniciais DEV:

- Validade absoluta: 24 horas.
- Inatividade máxima: 60 minutos.
- Atualização de atividade: até 60 segundos.

Externalizar os valores quando necessário.

Reutilizar a estratégia de sessões existentes.

Garantir:

- Expiração absoluta não prorrogável.
- Atualização monotônica de last_seen_at.
- Rejeição de sessões revogadas.
- Rejeição de sessões expiradas.
- Ausência de reativação por concorrência.
- Compatibilidade com múltiplas instâncias.

Não confundir expiração de sessão com:

- Exclusão da identidade.
- Exclusão de contatos.
- Liberação de e-mails reservados.
- Cancelamento definitivo de cadastro.

A expiração deverá revogar o acesso,
mas preservar os registros cadastrais.

A política de retenção de cadastros abandonados
permanece pendente.

## 23. Continuidade do cadastro

Implementar mecanismo de retomada segura
para usuários que perderam ou tiveram expirada
a sessão restrita.

A retomada deverá exigir:

- E-mail associado ao cadastro pendente.
- Senha correta.
- Estado cadastral compatível.
- Controles contra abuso.
- Validação de origem.
- Proteção contra enumeração.

Como os contatos ainda não foram verificados,
essa autenticação representa apenas comprovação
da credencial criada no cadastro.

Não representa comprovação de titularidade
do endereço de e-mail.

A retomada deverá emitir exclusivamente
uma sessão restrita.

Não retornar sessão normal.

Não permitir retomada por:

- UUID isolado.
- E-mail sem senha.
- WhatsApp sem senha.
- Nome.
- Contato arbitrário fornecido pelo cliente.

Restringir o mecanismo a cadastros pendentes.

Não implementar recuperação de senha
neste requisito.

Aplicar o mesmo cuidado contra diferenças
de tempo observado no RF005.

## 24. Revogação das sessões de cadastro

Implementar revogação persistente.

Permitir:

- Revogação da sessão corrente.
- Revogação interna das sessões restritas
  associadas a determinado usuário.
- Revogação durante nova emissão,
  conforme política documentada.

Não revogar sessões normais de outros usuários.

Adotar política de revogação de sessões restritas
após alteração bem-sucedida de contatos, emitindo
novo contexto de sessão e CSRF para o solicitante.

A alteração de contatos e a revogação correspondente
deverão utilizar coordenação transacional.

Não permitir que sessões previamente revogadas
voltem a ser utilizadas.

A futura ativação da conta deverá revogar
todas as sessões restritas remanescentes.

Não implementar ativação neste RF.

## 25. Gerenciamento de contatos pendentes

Permitir alteração exclusivamente dos contatos
ainda não verificados da própria conta pendente.

A operação deverá exigir:

- Sessão restrita válida.
- Estado cadastral compatível.
- Origem autorizada.
- Token CSRF válido.
- Reautenticação por senha.
- Rate limiting apropriado.
- Validação dos novos contatos.

Não aceitar user_id informado pelo cliente
como autoridade sobre o recurso.

Resolver a identidade exclusivamente
pela sessão restrita.

Não permitir alteração de contatos
pertencentes a terceiros.

Não disponibilizar gerenciamento geral
de contatos de contas ativas.

A alteração de contatos verificados deverá
ser implementada posteriormente conforme RN-016.

## 26. Substituição da lista de e-mails

Utilizar uma operação transacional para
atualizar a lista de e-mails pendentes.

O estado final deverá conter entre dois
e cinco endereços distintos.

Garantir que:

- Endereços preservados mantenham sua identidade.
- Novos contatos sejam criados sem verificação.
- Contatos removidos pertençam ao usuário corrente.
- Nenhum contato verificado seja removido ou alterado.
- A unicidade global continue protegida.
- A operação inteira seja revertida em caso de conflito.

Não permitir:

- Menos de dois e-mails no estado final.
- Mais de cinco e-mails no estado final.
- Duplicidades após normalização.
- Remoção de contatos de outras contas.
- Transferência de contatos de terceiros.

A remoção de registros não verificados
neste fluxo inicial é uma operação cadastral
restrita, não exclusão de conta.

A futura integração com desafios de verificação
deverá impedir reutilização de desafios associados
a contatos removidos ou substituídos.

Não criar desafios neste RF.

## 27. Substituição do WhatsApp pendente

Permitir substituição do contato WhatsApp
ainda não verificado.

Exigir as mesmas proteções aplicáveis
à alteração de e-mails.

O novo número deverá:

- Respeitar o formato existente.
- Permanecer não verificado.
- Ser associado ao mesmo UUID do usuário.

Não permitir alteração de um número
já verificado.

Não criar um segundo contato corrente
para o mesmo usuário.

Não implementar envio de mensagens
ou códigos de segurança.

## 28. Concorrência das operações cadastrais

Utilizar transações e bloqueios adequados
no PostgreSQL.

A alteração de contatos deverá coordenar
o acesso ao registro users correspondente.

Garantir que duas operações simultâneas
não permitam:

- Exceder cinco e-mails.
- Reduzir a lista abaixo de dois e-mails.
- Criar dois contatos WhatsApp.
- Duplicar endereços normalizados.
- Alterar contatos verificados.
- Perder alterações silenciosamente.
- Reutilizar uma sessão revogada.

Definir comportamento explícito para conflitos
de atualizações concorrentes.

Utilizar controle de versão do cadastro,
precondição HTTP ou mecanismo equivalente
quando necessário para prevenir sobrescritas
baseadas em informações desatualizadas.

Revalidar a sessão e a elegibilidade cadastral
dentro da fronteira transacional apropriada.

Não depender de locks em memória.

Não introduzir Redis.

Não criar um mecanismo genérico
de lock distribuído.

## 29. Endpoints

Implementar exclusivamente:

    POST   /api/v1/registration
    POST   /api/v1/registration/resume
    GET    /api/v1/registration/me
    PATCH  /api/v1/registration/contacts
    DELETE /api/v1/registration/session

Preservar os endpoints do RF001 e RF005.

Não criar endpoints administrativos.

Não criar endpoints de verificação
de contatos neste requisito.

Os novos endpoints deverão utilizar:

- JSON.
- Versionamento existente.
- Tratamento de erros consistente.
- Proteção CSRF.
- Política CORS existente.
- Respostas no-store.
- OpenAPI atualizado.

## 30. Endpoint de cadastro

    POST /api/v1/registration

Corpo de referência:

    {
      "name": "Cliente Sintético",
      "password": "senha sintetica de teste",
      "adult_declared": true,
      "emails": [
        "cliente1@example.com",
        "cliente2@example.com"
      ],
      "whatsapp": "+5511000000000"
    }

O endpoint deverá:

1. Validar Origin.
2. Validar Content-Type.
3. Validar o cabeçalho de proteção pré-sessão.
4. Validar tamanho da requisição.
5. Aplicar controles contra abuso.
6. Validar os dados cadastrais.
7. Criar a conta transacionalmente.
8. Criar sessão restrita.
9. Emitir cookies de cadastro.
10. Retornar representação mínima.

Resposta de referência:

    HTTP 201 Created

    {
      "registration": {
        "user_id": "uuid-do-usuario",
        "status": "pending_verification",
        "adult_declared": true,
        "contacts": {
          "emails": [
            {
              "id": "uuid-do-contato",
              "email": "cliente1@example.com",
              "verified": false
            },
            {
              "id": "uuid-do-contato",
              "email": "cliente2@example.com",
              "verified": false
            }
          ],
          "whatsapp": {
            "id": "uuid-do-contato",
            "phone_number": "+5511000000000",
            "verified": false
          }
        }
      }
    }

A representação poderá ser ajustada para manter
consistência com os padrões existentes.

Não retornar password_digest, tokens,
segredos ou informações administrativas.

## 31. Endpoint de retomada

    POST /api/v1/registration/resume

Corpo de referência:

    {
      "email": "cliente1@example.com",
      "password": "senha sintetica de teste"
    }

Em caso de sucesso:

    HTTP 200 OK

Criar nova sessão restrita e retornar
a representação do cadastro pendente.

Não emitir cookie de autenticação normal.

Não aceitar uma conta ativa ou uma identidade
administrativa como cadastro pendente.

Utilizar resposta genérica para falhas
de credenciais ou inelegibilidade.

Não revelar qual condição provocou a rejeição.

## 32. Endpoint de consulta do cadastro

    GET /api/v1/registration/me

Exigir sessão restrita válida.

Retornar exclusivamente os dados necessários
à continuidade do próprio cadastro:

- UUID do usuário.
- Nome.
- Estado cadastral.
- Declaração de maioridade registrada.
- E-mails cadastrados.
- Estado de verificação dos e-mails.
- WhatsApp cadastrado.
- Estado de verificação do WhatsApp.
- Versão do cadastro, quando utilizada.

Não retornar:

- Password digest.
- Token digest.
- Segredos.
- Contadores de segurança.
- Informações de outras contas.
- Dados administrativos.

Não aceitar parâmetros para selecionar
outro usuário.

## 33. Endpoint de alteração de contatos

    PATCH /api/v1/registration/contacts

Corpo de referência:

    {
      "password": "senha sintetica de teste",
      "emails": [
        "cliente1@example.com",
        "novo@example.com"
      ],
      "whatsapp": "+5511000000001"
    }

Exigir:

- Sessão restrita.
- Origem autorizada.
- CSRF válido.
- Senha correta.
- Estado cadastral compatível.
- Controle de concorrência.
- Rate limiting.

Permitir alteração de e-mails, WhatsApp
ou ambos conforme contrato documentado.

Não aceitar lista vazia para remover
todos os contatos.

Não aceitar null como mecanismo implícito
de exclusão.

Não permitir alteração de campos fora
do contrato.

Não aceitar:

- user_id.
- password_digest.
- verified_at.
- registration_status.
- registration_completed_at.
- adult_declared_at.
- created_at.

Retornar a representação atualizada
e emitir o novo contexto de sessão,
conforme política de revogação.

## 34. Encerramento da sessão restrita

    DELETE /api/v1/registration/session

Exigir validação de origem e proteção
CSRF quando houver sessão válida.

Revogar a sessão de cadastro corrente.

Remover os cookies correspondentes.

Resposta:

    HTTP 204 No Content

A operação deverá ser idempotente.

Não excluir o cadastro.

Não excluir contatos.

Não revogar uma sessão normal apenas
porque a sessão de cadastro foi encerrada.

Não implementar cancelamento de conta.

## 35. Rate limiting de cadastro

Reutilizar a infraestrutura compartilhada
do RF005.

Criar escopos independentes para:

- Criação de cadastro.
- Retomada de cadastro.
- Reautenticação para alteração de contatos.

Adotar valores iniciais DEV de referência:

### Criação de cadastro

- Cinco tentativas por IP em 15 minutos.

### Retomada

- Cinco tentativas por identidade em 15 minutos.
- Trinta tentativas por IP em 15 minutos.

### Alteração de contatos

- Cinco tentativas por identidade em 15 minutos.
- Limite complementar por IP.

Os valores poderão ser ajustados
mediante justificativa técnica.

Não apresentar esses valores como
política definitiva de produção.

Limitar tentativas antes de BCrypt
ou operações transacionais dispendiosas.

Não permitir que uma tentativa de cadastro
com e-mail de terceiro consuma diretamente
a cota de login normal desse terceiro.

Preservar a separação entre escopos.

Utilizar HMAC-SHA256 conforme arquitetura
existente, com separação por finalidade.

Não armazenar IP ou e-mail em texto puro
nos registros do limitador.

Não introduzir CAPTCHA neste requisito.

Documentar a necessidade futura de proteção
de borda contra automação, cadastros massivos
e abuso de reservas de e-mails.

## 36. CSRF e CORS

Reutilizar os mecanismos do RF005.

Para cadastro e retomada, exigir:

- Origin confiável.
- Content-Type application/json.
- X-Capsule-Client: web.
- Política CORS compatível.

Para alteração de contatos e logout restrito:

- Origin autorizado.
- X-CSRF-Token vinculado à sessão de cadastro.

Não aceitar token CSRF de sessão normal
em uma sessão de cadastro.

Não aceitar token CSRF de outra sessão restrita.

Preservar:

- Allowlist de origens.
- Comparação exata.
- Ausência de wildcard com credenciais.
- Restrição de métodos e cabeçalhos.
- Cookies host-only.
- HTTPS obrigatório fora dos ambientes
  locais expressamente autorizados.

Não criar uma segunda implementação
incompatível com a segurança do RF005.

## 37. Limites de requisição

Definir limites técnicos apropriados.

Valor inicial de referência:

    8192 bytes

Aplicar o limite ao corpo efetivamente recebido,
inclusive quando não houver Content-Length
confiável.

Validar:

- Tamanho do corpo.
- Estrutura JSON.
- Tipo dos parâmetros.
- Quantidade de e-mails.
- Tamanho individual dos campos.
- Campos inesperados.
- Codificação válida.
- Ausência de caracteres proibidos.

Não executar BCrypt para entradas estruturalmente
inválidas ou já rejeitadas pelo controle de abuso.

Não criar respostas que reproduzam
o conteúdo integral da solicitação.

Não aceitar mass assignment de atributos
de segurança.

## 38. Contrato de erros

Utilizar o padrão HTTP estabelecido no RF005.

Status previstos:

- 200: consulta ou atualização bem-sucedida.
- 201: cadastro criado.
- 204: sessão encerrada.
- 400: requisição inválida.
- 401: credenciais ou sessão inválidas.
- 403: operação não autorizada.
- 409: conflito cadastral ou de concorrência.
- 413: corpo excessivamente grande.
- 415: formato de conteúdo não suportado.
- 422: dados cadastrais inválidos.
- 429: limite de tentativas atingido.
- 503: dependência indisponível.

Utilizar códigos estáveis e documentados.

Não revelar conflitos de unicidade contendo
informações de outras contas.

Não retornar mensagens SQL.

Não retornar stack traces.

Não transformar falhas de banco em sucesso.

Não permitir cadastro sem rate limiting
quando o PostgreSQL estiver indisponível.

## 39. Logging e privacidade

Revisar os filtros existentes.

Proteger:

- name.
- email.
- emails.
- phone_number.
- whatsapp.
- password.
- password_digest.
- token.
- token_digest.
- csrf_token.
- Cookies.
- Cabeçalhos de autenticação.

Garantir filtragem de listas e parâmetros aninhados.

Não registrar o corpo completo do cadastro.

Não registrar contatos em exceções de unicidade.

Não registrar bind parameters contendo
informações pessoais sem proteção adequada.

Registrar somente informações técnicas necessárias:

- Request ID.
- Categoria da operação.
- Resultado genérico.
- Categoria de erro.
- Instante UTC.
- Duração.

Não utilizar dados pessoais reais em testes.

Não implementar uma trilha permanente
de auditoria comercial neste requisito.

## 40. Limpeza de sessões de cadastro

Estender o mecanismo existente de limpeza
de registros técnicos quando apropriado.

Remover sessões de cadastro expiradas
ou revogadas após o período técnico definido.

Valor de referência DEV:

- Sete dias após expiração absoluta ou revogação.

Utilizar:

- Lotes limitados.
- Processamento idempotente.
- Coordenação segura entre workers.
- Estratégia existente com SKIP LOCKED,
  quando aplicável.

Preservar sessões válidas.

Não excluir automaticamente:

- Usuários.
- E-mails.
- Telefones.
- Cadastros pendentes.
- Cápsulas.
- Registros comerciais.

Não considerar o período de retenção
de sessões como política de retenção
de dados cadastrais.

A política de cadastros abandonados deverá
ser definida separadamente.

## 41. Restrição de disponibilidade

O fluxo de cadastro deste requisito deverá
ser disponibilizado somente nos ambientes
DEV e test autorizados.

Fora desses ambientes, manter os endpoints
de cadastro indisponíveis até revisão explícita.

Utilizar configuração fechada por padrão.

A habilitação não poderá contornar:

- Elegibilidade.
- Rate limiting.
- Proteção CSRF.
- Requisitos de senha.
- Restrições de sessão.

Não depender de uma flag recebida
na requisição HTTP.

Não realizar deploy público.

A liberação futura dependerá de:

- Verificação dos contatos.
- Política de reserva de e-mails.
- Política de recuperação.
- Aceites jurídicos aplicáveis.
- Revisão de privacidade.
- Validação de segurança.
- Infraestrutura homologada.

## 42. Migrations e integridade do banco

Criar migrations incrementais para:

- Estado e timestamps cadastrais.
- registration_sessions.
- Novos escopos de rate limiting,
  quando necessário.

Preservar dados anteriores.

Não criar senhas para usuários existentes.

Não verificar contatos automaticamente.

Não ativar contas existentes.

Não remover constraints existentes.

Não modificar migrations históricas.

Atualizar db/schema.rb.

Validar:

1. Banco novo.
2. Migração incremental desde RF005.
3. Preservação dos registros existentes.
4. Preservação do Solid Queue.
5. Preservação de sessões normais.
6. Rollback descartável.
7. Reaplicação das migrations.
8. Correspondência do schema exportado.

Documentar impactos de rollback
sobre sessões e dados cadastrais.

Não executar rollback destrutivo
em ambiente compartilhado.

## 43. Estrutura de código

Estrutura de referência:

    app/
    ├── controllers/
    │   └── api/v1/registration/
    │       ├── registrations_controller.rb
    │       ├── sessions_controller.rb
    │       └── contacts_controller.rb
    ├── models/
    │   └── registration_session.rb
    └── services/
        └── registration/
            ├── create_account.rb
            ├── resume.rb
            ├── session_manager.rb
            ├── update_contacts.rb
            ├── configuration.rb
            └── errors.rb

Adaptar à estrutura efetivamente existente.

Priorizar reutilização dos componentes
de autenticação do RF005.

Não duplicar serviços de:

- Hash de senha.
- Geração de tokens.
- Cálculo de digests.
- Validação de origem.
- Proteção CSRF.
- Rate limiting.

Manter isolamento explícito de finalidade
entre sessões normais e restritas.

Não criar abstrações sem uso concreto.

## 44. Testes de cadastro

Implementar testes RSpec para:

- Cadastro válido com dois e-mails.
- Cadastro válido com cinco e-mails.
- Nome ausente.
- Nome inválido.
- Senha ausente.
- Senha abaixo do mínimo.
- Senha acima do limite de bytes.
- Senha Unicode válida.
- Ausência de declaração de maioridade.
- Declaração false.
- Declaração com tipo incorreto.
- Menos de dois e-mails.
- Mais de cinco e-mails.
- E-mail estruturalmente inválido.
- E-mails duplicados.
- Duplicidade após normalização.
- Conflito com e-mail de outra conta.
- WhatsApp ausente.
- WhatsApp inválido.
- UUID permanente.
- Estado pending_verification.
- Contatos inicialmente não verificados.
- Ausência de credenciais em texto puro.
- Ausência de ativação automática.
- Ausência de sessão normal.

Validar os resultados persistidos,
não somente os status HTTP.

## 45. Testes de atomicidade

Simular falhas durante:

- Criação da identidade.
- Persistência de um dos e-mails.
- Criação do WhatsApp.
- Criação da sessão restrita.
- Atualização dos contatos.
- Revogação das sessões anteriores.

Confirmar rollback integral das alterações
cadastrais correspondentes.

Confirmar ausência de registros órfãos.

Validar que uma falha de unicidade não
deixa o usuário parcialmente cadastrado.

Testar comportamento diante de concorrência.

Não utilizar apenas doubles para comprovar
garantias transacionais do PostgreSQL.

## 46. Testes de sessões restritas

Validar:

- Geração segura do token.
- Persistência somente do digest.
- Sessão válida.
- Sessão ausente.
- Sessão inválida.
- Sessão expirada.
- Expiração por inatividade.
- Sessão revogada.
- Revogação idempotente.
- Atualização monotônica de atividade.
- Cookies de cadastro independentes.
- Ausência de token de sessão no JSON.
- Encerramento da sessão.
- Revogação após alteração de contatos.
- Rejeição de sessão normal no cadastro.
- Rejeição de sessão restrita em /auth/me.
- Rejeição de digest utilizado como credencial.
- Ausência de reativação por concorrência.

Utilizar relógio controlado nos testes.

Não utilizar esperas prolongadas.

## 47. Testes de retomada

Validar:

- Retomada com credenciais corretas.
- Senha incorreta.
- E-mail inexistente.
- Cadastro não elegível.
- Retomada por e-mail alternativo.
- Emissão exclusiva de sessão restrita.
- Rejeição de identidade administrativa.
- Respostas genéricas.
- Proteção contra enumeração.
- Rate limiting.
- Ausência de recuperação de senha.
- Ausência de marcação automática
  de contatos como verificados.

A retomada não poderá modificar
a titularidade de contatos.

## 48. Testes de alteração de contatos

Validar:

- Inclusão de e-mail pendente.
- Remoção de e-mail pendente.
- Substituição de e-mail pendente.
- Preservação de contatos não alterados.
- Substituição de WhatsApp pendente.
- Rejeição de menos de dois e-mails.
- Rejeição de mais de cinco e-mails.
- Rejeição de endereços duplicados.
- Rejeição de endereço de outra conta.
- Rejeição de contato verificado alterado.
- Rejeição de remoção de contato verificado.
- Rejeição de senha incorreta.
- Rejeição de sessão inválida.
- Rejeição de CSRF inválido.
- Rejeição de campos proibidos.
- Preservação do UUID do cliente.
- Rollback em caso de falha.
- Rotação do contexto de sessão.
- Rejeição de atualização desatualizada.

Não depender de verificações realizadas
por serviços externos.

## 49. Testes de segurança

Validar obrigatoriamente:

- CORS restrito.
- Origin ausente ou inválido.
- CSRF ausente.
- CSRF de outra sessão.
- CSRF de sessão normal.
- Mass assignment de verified_at.
- Mass assignment de registration_status.
- Tentativa de informar UUID de terceiro.
- Tentativa de alterar password_digest.
- Corpo excessivamente grande.
- JSON inválido.
- Tipos de parâmetros inválidos.
- Ausência de dados sensíveis nos logs.
- Ausência de dados de terceiros nas respostas.
- Cookies seguros.
- Respostas no-store.
- Rate limiting independente do login normal.
- Falha fechada diante de indisponibilidade.
- Ausência de rotas administrativas novas.
- Ausência de ativação pública.
- Bloqueio do cadastro fora dos ambientes
  autorizados.

Não alegar segurança absoluta contra enumeração,
automação ou reserva abusiva de contatos.

## 50. Testes de concorrência

Validar utilizando PostgreSQL real:

### Cadastro simultâneo

Duas solicitações tentam criar contas com
endereços equivalentes após normalização.

Confirmar:

- Somente um cadastro é confirmado.
- Não existem usuários parcialmente persistidos.
- Não existem contatos órfãos.

### Alteração simultânea

Duas solicitações tentam alterar
os contatos da mesma conta.

Confirmar:

- Quantidade final entre dois e cinco e-mails.
- Um único WhatsApp corrente.
- Ausência de duplicidades.
- Preservação dos contatos verificados.
- Tratamento explícito de conflito.
- Ausência de sobrescrita silenciosa.

### Sessões

Duas operações tentam utilizar uma sessão
durante alteração de contatos e revogação.

Confirmar:

- A revogação permanece efetiva.
- A sessão anterior não é reativada.
- A alteração respeita as precondições
  transacionais de segurança.

## 51. Validação entre réplicas

Executar:

- Duas instâncias Rails.
- Dois workers.
- Um PostgreSQL compartilhado.

Não exigir SeaweedFS.

Validar:

1. Criar cadastro pela primeira API.
2. Consultar o cadastro pela segunda API.
3. Alterar contatos pela segunda API.
4. Confirmar persistência pela primeira API.
5. Confirmar rejeição da sessão antiga.
6. Retomar o cadastro pela primeira API.
7. Encerrar a sessão pela segunda API.
8. Confirmar rejeição em ambas.

Validar também:

- Rate limiting compartilhado.
- Unicidade concorrente.
- Integridade transacional.
- Preservação dos health checks.
- Funcionamento normal dos workers.

Não criar endpoints temporários de diagnóstico.

Não realizar benchmark ou teste de carga.

## 52. Documentação do banco

Utilizar a skill database-documentation.

Atualizar:

    docs/database/SCHEMA.md
    docs/database/DATA_MODEL.md
    docs/database/ERD.md
    docs/database/README.md

Documentar:

- Campos cadastrais adicionados.
- Estados implementados.
- registration_sessions.
- Relacionamentos.
- Índices.
- Constraints.
- Escopos de rate limiting.
- Cardinalidade dos contatos.
- Transações.
- Controle de concorrência.
- Revogação.
- Limitações.
- Dependências do RF007.

Não documentar estados futuros como
funcionalidades disponíveis.

## 53. Documentação da API

Utilizar a skill api-documentation.

Atualizar:

    docs/api/openapi.yaml

Documentar os cinco endpoints implementados.

Incluir:

- Request bodies.
- Tipos.
- Campos obrigatórios.
- Limites.
- Respostas.
- Erros.
- Cookies de cadastro.
- CSRF.
- CORS.
- Rate limiting.
- Retry-After.
- Controle de concorrência.
- Exemplos sintéticos.
- Restrições de ambiente.

Representar a autenticação de cadastro
como esquema de segurança independente
da autenticação normal.

Não incluir tokens ou credenciais reais.

Não documentar endpoints de verificação
que ainda não existem.

Validar o contrato OpenAPI.

## 54. Documentação de segurança

Criar:

    docs/security/REGISTRATION_SECURITY.md

Documentar:

- Fronteiras do cadastro.
- Sessão restrita.
- Separação de finalidade dos tokens.
- Reautenticação.
- Correção de contatos.
- Proteção CSRF.
- Rate limiting.
- Controle de concorrência.
- Prevenção de mass assignment.
- Minimização de dados.
- Autodeclaração de maioridade.
- Risco de enumeração.
- Risco de reserva abusiva de e-mails.
- Ausência de verificação de titularidade.
- Política de disponibilidade DEV.
- Dependências para liberação pública.

Atualizar AUTHENTICATION.md quando necessário
para documentar a separação entre as sessões.

## 55. Documentação operacional

Criar:

    docs/operations/REGISTRATION_DEV.md

Documentar:

- Configuração do ambiente.
- Habilitação do fluxo DEV.
- Criação de cadastro sintético.
- Consulta do cadastro.
- Alteração de contatos.
- Retomada.
- Encerramento da sessão.
- Expiração.
- Diagnóstico de erros.
- Diagnóstico de CSRF.
- Diagnóstico de rate limiting.
- Execução dos testes.
- Validação entre réplicas.

Não disponibilizar procedimentos que
ativem contas ignorando verificações.

Não criar comandos genéricos para marcar
contatos como verificados.

A preparação de estados sintéticos
de teste deverá permanecer restrita
à infraestrutura automatizada de testes.

## 56. ADR

Criar o próximo ADR disponível.

Título de referência:

    ADR-006 — Cadastro e sessões restritas

Registrar:

- Identidade permanente desde o cadastro.
- Criação transacional.
- Modelagem dos contatos.
- Estado cadastral.
- Sessão independente.
- Retomada por credenciais.
- Reautenticação para alteração de contatos.
- Política de revogação.
- Controle de concorrência.
- Rate limiting.
- Reserva inicial de e-mails.
- Limitações de titularidade.
- Restrições de ambiente.
- Alternativas avaliadas.
- Consequências.
- Decisões pendentes.

Não apresentar propostas jurídicas
ou comerciais como aprovadas.

## 57. Documentação geral

Atualizar:

- README.md.
- CHANGELOG.md.

Revisar:

- AGENTS.md.
- docs/architecture/SCALABILITY.md.

Atualizar somente quando necessário.

Preservar os documentos oficiais.

Não alterar unilateralmente:

- BUSINESS_RULES.md.
- SECURITY.md.
- PENDING_DECISIONS.md.
- ARCHITECTURE.md oficial.
- ROADMAP.md oficial.

Registrar novas questões no ADR
e no relatório de implementação.

Atualizar a versão de referência para 0.6.0,
conforme a estratégia existente.

## 58. Integração contínua

Preservar o workflow principal.

Incluir os novos testes pertinentes
na suíte padrão.

Não exigir SeaweedFS.

Utilizar exclusivamente:

- PostgreSQL de teste isolado.
- Dados sintéticos.
- Configurações de teste.
- Segredos descartáveis de teste.

Não depender de serviços externos
de e-mail ou WhatsApp.

Não realizar deploy.

Distinguir validações locais de execuções
na infraestrutura hospedada.

## 59. Qualidade e regressão

Executar obrigatoriamente:

- Suíte padrão RSpec.
- Testes de cadastro.
- Testes de sessões restritas.
- Testes de retomada.
- Testes de alteração de contatos.
- Testes de atomicidade.
- Testes de concorrência.
- Testes de segurança pertinentes.
- Testes de migrations.
- Validação entre réplicas.
- RuboCop.
- Brakeman.
- Validação OpenAPI.
- Validação Compose.
- Health checks existentes.

Executar Bundler Audit quando houver
alterações de dependências ou exigência
do workflow existente.

Preservar a suíte padrão anterior.

Não exigir a execução integral dos testes
reais de SeaweedFS ou dos verificadores
criptográficos sem alterações relacionadas.

Registrar testes executados e não executados.

Não ocultar falhas ou reduzir controles
de segurança para obter aprovação.

## 60. Restrições de escopo

Não implementar:

- Envio de e-mails.
- Envio de mensagens WhatsApp.
- Integração com SMTP.
- Integração com fornecedores externos.
- Verificação de contatos.
- Geração de códigos de verificação.
- Ativação pública definitiva.
- Recuperação de senha.
- Recuperação de conta.
- Códigos de recuperação.
- Alteração de senha.
- Alteração de contatos verificados.
- Gerenciamento de contatos de contas ativas.
- MFA.
- TOTP.
- Login administrativo.
- Autorização administrativa.
- Login social.
- JWT.
- CAPTCHA.
- Verificação documental de idade.
- Termos jurídicos fictícios.
- Política definitiva de retenção.
- Exclusão de contas.
- Limpeza automática de usuários abandonados.
- Transferência de contatos entre contas.
- Publicação de cápsulas.
- Depósitos.
- Pagamentos.
- Upload de vídeos.
- Criptografia de memórias.
- Infraestrutura de STAGING.
- Infraestrutura de PROD.

Não resolver unilateralmente:

- PD-04.
- PD-07.
- PD-12.
- PD-16.
- PD-17.

Não iniciar automaticamente o RF007.

## 61. Critérios de aceitação

O RF006 será considerado concluído quando:

- [ ] O cadastro inicial estiver funcional.
- [ ] A identidade UUID for permanente.
- [ ] A declaração de maioridade for obrigatória.
- [ ] A política de senha do RF005 for reutilizada.
- [ ] Forem exigidos entre dois e cinco e-mails.
- [ ] Um WhatsApp for exigido.
- [ ] Os contatos forem inicialmente não verificados.
- [ ] A criação cadastral for transacional.
- [ ] Não existirem registros órfãos após falhas.
- [ ] A unicidade global dos e-mails for preservada.
- [ ] A concorrência de cadastro estiver validada.
- [ ] registration_sessions estiver implementada.
- [ ] Os tokens forem armazenados somente por digest.
- [ ] Os cookies forem independentes.
- [ ] A sessão restrita não permitir autenticação normal.
- [ ] A consulta do próprio cadastro estiver funcional.
- [ ] A retomada por credenciais estiver funcional.
- [ ] A alteração de contatos pendentes estiver funcional.
- [ ] A alteração exigir reautenticação.
- [ ] Contatos verificados estiverem protegidos.
- [ ] Alterações concorrentes forem controladas.
- [ ] A revogação de sessões estiver funcional.
- [ ] CSRF e CORS estiverem protegidos.
- [ ] Rate limiting estiver funcional.
- [ ] As operações funcionarem entre réplicas.
- [ ] O cadastro estiver restrito aos ambientes autorizados.
- [ ] A conta permanecer pendente de verificação.
- [ ] Nenhuma ativação pública estiver disponível.
- [ ] Nenhuma integração externa tiver sido criada.
- [ ] Os logs estiverem protegidos.
- [ ] As migrations estiverem validadas.
- [ ] Os testes automatizados estiverem aprovados.
- [ ] A regressão do RF005 estiver aprovada.
- [ ] RuboCop estiver aprovado.
- [ ] As verificações de segurança pertinentes tiverem
      sido executadas.
- [ ] OpenAPI estiver atualizado e validado.
- [ ] A documentação do banco estiver atualizada.
- [ ] A documentação de segurança estiver criada.
- [ ] A documentação operacional estiver criada.
- [ ] O ADR estiver registrado.
- [ ] O CHANGELOG estiver atualizado.
- [ ] As decisões pendentes estiverem documentadas.
- [ ] Nenhuma funcionalidade fora do escopo tiver
      sido implementada.

## 62. Relatório de implementação

Criar:

    docs/rf/RF006.md

O relatório deverá conter:

1. Resumo da implementação.
2. Fluxo cadastral implementado.
3. Campos obrigatórios.
4. Estados cadastrais.
5. Estratégia de identidade.
6. Estratégia transacional.
7. Migrations.
8. Novas tabelas.
9. Índices e constraints.
10. Política de senhas.
11. Política de normalização.
12. Tratamento da declaração de maioridade.
13. Modelagem dos contatos.
14. Estratégia de reserva dos e-mails.
15. Sessões restritas.
16. Cookies.
17. CSRF e CORS.
18. Expiração e revogação.
19. Retomada do cadastro.
20. Alteração de contatos.
21. Reautenticação.
22. Controle de concorrência.
23. Rate limiting.
24. Endpoints implementados.
25. Contratos HTTP.
26. Restrições de ambiente.
27. Arquivos criados.
28. Arquivos modificados.
29. Dependências adicionadas, se houver.
30. Resultados dos testes de cadastro.
31. Resultados dos testes de atomicidade.
32. Resultados dos testes de sessões.
33. Resultados dos testes de segurança.
34. Resultados dos testes de concorrência.
35. Resultados entre réplicas.
36. Resultados das migrations.
37. Resultados da regressão.
38. Resultado do RuboCop.
39. Resultado do Brakeman.
40. Resultado do Bundler Audit, quando executado.
41. Resultado da validação OpenAPI.
42. Documentação atualizada.
43. Decisões técnicas tomadas.
44. Limitações identificadas.
45. Testes não executados e justificativas.
46. Pendências e conflitos documentais.
47. Checklist dos critérios de aceitação.

Identificar qualquer diferença entre
a proposta deste requisito e a implementação.

Não registrar informações pessoais ou segredos.

Não declarar testes não executados como aprovados.

Não ocultar falhas ou bloqueios.

Não declarar a API pronta para cadastro público
de clientes reais.

## 63. Resultado esperado

Ao concluir o RF006, a Capsule API deverá possuir
um fluxo inicial de cadastro de clientes funcional,
transacional e protegido no ambiente DEV.

O cliente sintético deverá conseguir:

- Criar sua identidade.
- Configurar sua senha.
- Declarar maioridade.
- Cadastrar seus contatos.
- Consultar seu cadastro pendente.
- Corrigir contatos ainda não verificados.
- Retomar o cadastro por credenciais.
- Encerrar sua sessão restrita.

A identidade deverá permanecer independente
dos contatos cadastrados.

Nenhuma sessão restrita deverá conceder
acesso às funcionalidades comerciais.

Os contatos permanecerão não verificados.


A infraestrutura estará preparada para receber
a verificação de e-mails e WhatsApp no RF007.