# PostgreSQL

No Compose DEV, PostgreSQL 17.12 usa UTF-8, UTC, rede interna sem publicação de porta e volume persistente `postgres_data`. Rails usa UTC para Active Record e o fuso da aplicação. O bootstrap explícito cria os bancos e papéis DEV separados. A senha de superusuário fica no serviço db e no container operacional de bootstrap.

| Ambiente | Banco lógico |
| --- | --- |
| DEV | `capsule_development` |
| Teste | `capsule_test`, com rejeição de `DATABASE_URL` para evitar apontamento acidental a outro ambiente |
| Staging e produção | Banco e credenciais próprios configurados externamente |

DEV e teste usam bancos lógicos diferentes do mesmo PostgreSQL local. A CI cria uma instância PostgreSQL exclusiva e prepara somente o banco de teste. A fila e o Active Record usam a mesma base do ambiente, com pools por processo. Solid Queue coordena consumidores no PostgreSQL e persiste os trabalhos durante a indisponibilidade temporária dos workers.

Execute `db:prepare` para preparar cada ambiente e `db:migrate` em uma instância de operação controlada. A migration inicial cria tabelas e chaves estrangeiras em uma transação e é reversível pelo Rails. O rollback derruba essas tabelas e perderia os jobs que elas contêm. Para futuras alterações, avalie locks, backfill e compatibilidade entre versões no rollout. Geradores Rails usam UUID como chave primária padrão para futuros modelos. PostgreSQL fornece `gen_random_uuid()` nativamente. Tabelas técnicas preservam os tipos do Rails e do Solid Queue.

Veja o [catálogo de tabelas](SCHEMA.md) e a [configuração de escala e pools](../architecture/SCALABILITY.md).

## Domínios e testes

O [modelo conceitual](DATA_MODEL.md) registra entidades atuais e planejadas. O [catálogo](SCHEMA.md) é a referência de campos e constraints físicas. Os [diagramas](ERD.md) apresentam relações físicas e conceitos futuros.

As tabelas do RF004 usam UUID v4 nativo, timestamps UTC, FKs restritivas e índices únicos para e-mails canônicos e telefone corrente por conta. A unicidade fica no PostgreSQL e é segura entre processos concorrentes. Para consultas por e-mail, use os atributos Active Record normalizados. A política ASCII trata diferenças de caixa, preserva pontos e sufixos e exige forma canônica em SQL direto.

Para um banco existente, rode `docker compose run --rm migrate` em um único processo de operação. Para uma instalação nova, `db:prepare` carrega o schema final. A migração do RF004 cria as cinco novas tabelas vazias em uma transação, sem backfill e sem alterar tabelas técnicas. Um rollback da migração derruba as cinco tabelas de domínio e seus dados. Execute `db:rollback STEP=1` somente em projeto descartável preparado para o ensaio.

Depois de preparar o banco de testes, execute `RAILS_ENV=test docker compose run --rm migrate bundle exec rspec spec/models spec/database`. Esses testes usam PostgreSQL, com escritas sintéticas e transações para isolamento. A prova de concorrência abre conexões independentes e remove os registros sintéticos que criou.

## Autenticação RF005

A migration `20261210020000_add_authentication_foundation.rb` acrescenta os digests opcionais às identidades existentes e cria tabelas para sessões públicas, sessões administrativas futuras e limites de autenticação. Execute `db:migrate` como operação controlada. Rollback remove os digests configurados e as novas tabelas, portanto o ensaio de rollback exige banco descartável. A primeira migração preserva registros existentes e suas senhas continuam ausentes até provisionamento nos fluxos próprios.

A expiração e a revogação são verificadas pela API e a retenção por Solid Queue é uma manutenção separada. [Schema](SCHEMA.md) · [Operação de sessões e limpeza](../operations/AUTHENTICATION_DEV.md)

## Verificação RF007

Aplique a migration `20261211010000` antes de iniciar a versão nova. Ela acrescenta índice composto nos contatos e constraints, sem reclassificar contas existentes. Para habilitar a verificação, toda API e todo worker devem conhecer o RF007. O rollback anterior à primeira conclusão descarta os desafios e seus contadores. A migration recusa rollback a partir da primeira conta em `contacts_verified`. [Schema](SCHEMA.md) · [Operação DEV](../operations/CONTACT_VERIFICATION_DEV.md)

## Cadastro RF006

Aplique a migration uma vez antes de iniciar as novas réplicas. O schema acrescenta estado e versão a `users`, mantém sessões restritas em tabela própria e amplia os escopos do rate limiting. A suíte RSpec inclui rollback transacional, constraints e concorrência com conexões distintas. [Schema](SCHEMA.md) · [Operação DEV](../operations/REGISTRATION_DEV.md)

## Recuperação de senha RF008

Aplique a migration `20261211020000` antes de atualizar e habilitar todos os processos. O rollback elimina registros técnicos do RF008 e preserva senhas redefinidas e revogações já persistidas. [Schema](SCHEMA.md) · [Operação DEV](../operations/PASSWORD_RECOVERY_DEV.md)

## MFA RF009

A migration `20261211030000` introduz credenciais, contextos, códigos de recuperação MFA e avisos de cliente. Atualize todas as instâncias antes de habilitar. O rollback é bloqueado enquanto houver MFA ativo. [Schema](SCHEMA.md)

## Isolamento RF010

O bootstrap prepara os bancos e papéis operacionais. O migrador, dono dos objetos, executa `db:prepare db:operational_grants` após a preparação. [Matriz de privilégios](POSTGRESQL_ACCESS.md) · [Operação DEV](../operations/ADMINISTRATION_DEV.md)

## Gestão de cápsulas RF011

Aplique a migration `20261211050000` e os grants em uma única instância de operação antes de iniciar a nova API administrativa. A migration preserva UUID, autoria, descrição e data das cápsulas existentes e inicializa o estado e a versão como `draft` e `0`. A alteração de tabelas, os CHECKs validados e a criação de índices mantêm locks até o fim da transação. Em um banco populado, dimensione a janela observando tamanho e atividade dessas tabelas. Ative o provisionamento do novo papel após atualizar o processo administrativo.

O rollback estrutural é permitido antes de existirem operadores de cápsulas, provas ou valores de auditoria do RF011, preço, moeda ou versões editadas. Com dados do RF011, mantenha o schema e corrija o processo em uma versão compatível. [Schema](SCHEMA.md) · [Privilégios](POSTGRESQL_ACCESS.md)

## Publicação e capas RF012

Aplique a migration `20261211060000` e os grants antes da API administrativa nova. As tabelas de capas e primeira publicação começam vazias e os rascunhos permanecem válidos. O rollback é permitido antes de haver registros de capa, publicação, estados ativos, operadores de publicação ou provas do RF012. As alterações estruturais e a validação das FKs fazem parte da transação da migration. Avalie a janela de locks para uma base populada. [Catálogo](SCHEMA.md) · [Relatório](../rf/RF012.md)

## Catálogo público RF013

A migration `20261211070000` cria a view `public.public_capsules` e amplia os escopos permitidos do contador técnico. Aplique as migrations e os grants antes de iniciar a API pública. O dump Ruby inclui a definição da view para que `db:prepare` em um banco novo produza a mesma projeção. A reversão remove a view e os contadores transitórios do catálogo, preservando cápsulas, capas e cotas de autenticação. [Privilégios](POSTGRESQL_ACCESS.md) · [Operação DEV](../operations/CATALOG_DEV.md)

## Depósitos individuais RF014

A migration `20261212080000` acrescenta a tabela vazia e duas rotinas, sem backfill. A criação das FKs adquire locks nas tabelas referenciadas durante a migration. Execute a operação controlada `db:migrate db:operational_grants` antes de iniciar as réplicas 0.14.0. A versão anterior bloqueia edição de data de abertura e retorno a rascunho enquanto detectar o schema novo. O dump recria ambas as funções com EXECUTE de PUBLIC revogado.

O rollback do schema adquire lock exclusivo e só remove a tabela se estiver vazia. Se houver depósitos, preserve o schema aditivo durante um eventual rollback da aplicação. [Schema](SCHEMA.md) · [Privilégios](POSTGRESQL_ACCESS.md) · [RF014](../rf/RF014.md)

## Vídeos temporários RF015

A migration `20261212090000` cria apenas `deposit_videos` e seus índices e constraints. Aplique `db:migrate db:operational_grants` antes da versão 0.15.0. A FK usa um lock temporário no depósito durante a migração. A versão 0.14.0 bloqueia alterações de data e retorno a rascunho enquanto estiver diante do schema 0.15.0. Preserve a migração aplicada em eventual rollback de código com referências existentes. [Schema](SCHEMA.md) · [Privilégios](POSTGRESQL_ACCESS.md) · [RF015](../rf/RF015.md)


A migration `20261212100000` adiciona colunas anuláveis e atualiza os CHECKs de `deposit_videos`. As referências anteriores continuam consultáveis e podem receber uma solicitação de validação. Aplique a migration e os grants antes de iniciar o worker e a versão 0.16.0 da API. Faça a operação com baixa atividade em `deposit_videos`, pois a troca dos CHECKs toma lock exclusivo. O rollback de schema exige que todas as referências estejam no estado anterior `uploaded` e descarta as colunas novas. Preserve o schema aplicado ao reverter apenas a aplicação com resultados já registrados. [RF016](../rf/RF016.md)

## Processamento de vídeos RF017

A migration `20261213090000` acrescenta três colunas anuláveis ao original e cria a tabela de processamento. A troca dos CHECKs de `deposit_videos` adquire lock exclusivo. Aplique `db:migrate db:operational_grants` em operação controlada com baixa atividade e atualize a API e o worker em conjunto antes de habilitar as rotas. Um original já validado pode receber classificação pelo endpoint de validação. A expiração e o resultado anterior de validação são preservados.

A fila compartilha o PostgreSQL com os metadados. A solicitação usa um advisory lock transacional para conferir capacidade e gravar a referência e o job na mesma transação. A FK restritiva obriga a remover a referência de processamento antes de excluir a versão original. O rollback é permitido com a tabela de processamento vazia, restaura a regra anterior de validação e descarta as classificações DEV. Jobs de classificação legados ainda pendentes perdem sua referência e deixam de produzir efeito. Preserve o schema se houver resultados ou referências. [Schema](SCHEMA.md) · [Privilégios](POSTGRESQL_ACCESS.md)

## Pré-visualização e aprovação RF018

A migration `20261213100000` amplia as tabelas de vídeo e cria `deposit_video_approvals` no PostgreSQL principal. A identidade do conteúdo é preenchida por validação, processamento ou procedimento explícito de recuperação para registros sintéticos legados. A aplicação da migration e dos grants precede a atualização da API e dos workers. O rollback exige inspeção do descarte e das aprovações no banco. [Schema](SCHEMA.md) · [Privilégios](POSTGRESQL_ACCESS.md) · [Procedimento](../operations/STORAGE_DEV.md)

## Parâmetros criptográficos RF019

A migration `20261214090000` cria `capsule_key_parameters` vazia e instala os gatilhos de proteção da identidade. Aplique `db:migrate db:operational_grants` antes de atualizar o processo administrativo. Pause criações administrativas durante a troca de versão para que todas as novas cápsulas passem pela transação do RF019. A FK e o gatilho em `capsules` exigem locks de DDL durante a migração. O rollback estrutural exige uma tabela de parâmetros vazia. Preserve a migration em um rollback de código com dados históricos. [Schema](SCHEMA.md) · [Privilégios](POSTGRESQL_ACCESS.md)

## Custódia de chaves RF020

As tabelas de custódia e continuidade ficam no banco primário. O papel
estrutural aplica a migration e os grants antes de iniciar a custódia. A
inicialização dos HMACs exige ação explícita após a instalação dos arquivos.
A API administrativa lê apenas a projeção de estado. [Schema](SCHEMA.md#custódia-de-chaves-rf020) · [Privilégios](POSTGRESQL_ACCESS.md#custódia-rf020)

## Autoridade de nonces RF021

A autoridade usa PostgreSQL separado, volume próprio e migrations aplicadas
somente por `db:nonce_migrate`. O banco principal mantém as associações
RF019/RF020 e a fila existente. A autoridade conserva os totais monotônicos,
o estado global e eventos de transição. [Schema](SCHEMA.md#autoridade-de-nonces-rf021) · [Privilégios](POSTGRESQL_ACCESS.md#autoridade-de-nonces-rf021)

O RF023 usa o PostgreSQL principal para `encrypted_objects`, `encrypted_object_replicas` e `encrypted_object_transfers`. A migration deve ser aplicada pelo perfil estrutural antes do início do worker. Catálogo e Solid Queue compartilham a transação de enfileiramento inicial. [Estrutura](SCHEMA.md) · [Privilégios](POSTGRESQL_ACCESS.md)

A migration `20261214130000` adiciona a dimensão de saúde ao catálogo RF023 e as tabelas de incidentes e controle do agendamento. Solid Queue permanece no banco primário. O rollback é permitido antes de registrar incidentes ou candidatos corretivos. [Modelo](SCHEMA.md#integridade-e-recuperação-rf024) · [Grants](POSTGRESQL_ACCESS.md#integridade-e-reparo-em-dev-e-test)
