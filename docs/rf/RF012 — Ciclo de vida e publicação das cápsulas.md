# RF012 — Ciclo de vida e publicação das cápsulas

## 1. Identificação

- Projeto: Capsule API
- Requisito: RF012 — Revisado
- Dependências: RF003, RF010 e RF011
- Versão de referência: 0.12.0
- Ambiente: DEV/test

Este documento substitui a proposta anterior do RF012.

## 2. Objetivo

Implementar o ciclo de vida inicial das cápsulas,
incluindo gerenciamento da imagem de capa,
publicação, suspensão e retomada.

Consolidar as decisões aprovadas da PD-18 e a
estratégia de homologação progressiva do projeto.

Estabelecer o contrato completo do ciclo de vida,
implementando somente os estados e transições
cujas dependências estejam disponíveis.

Separar publicação administrativa de prontidão
comercial efetiva.

## 3. Referências

Seguir o AGENTS.md e consultar:

- docs/project/PROJECT_SPECIFICATION.md.
- docs/project/BUSINESS_RULES.md.
- docs/project/ARCHITECTURE.md.
- docs/project/SECURITY.md.
- docs/project/PENDING_DECISIONS.md.
- docs/project/ROADMAP.md.
- docs/project/TECHNICAL_REVIEW_BACKLOG.md.
- docs/database/POSTGRESQL_ACCESS.md.
- Relatórios RF003, RF010 e RF011.

Observar especialmente RN-001 a RN-005, RN-011,
RN-019 a RN-023, RN-026 e RN-029.

Utilizar as skills database-documentation e
api-documentation.

Preservar as demais decisões oficiais pendentes.

## 4. Decisões aprovadas — PD-18

### 4.1 Campos obrigatórios

Para criação de rascunho:

- UUID gerado automaticamente.
- Nome.
- Administrador responsável pela criação.
- Instante de criação.

Para publicação:

- UUID.
- Nome válido.
- Descrição não vazia.
- Imagem de capa válida e disponível.
- Data de abertura.
- Preço positivo por depósito.
- Moeda definida.
- Autoria administrativa.
- Instante de criação.
- Instante da primeira publicação.

Os campos técnicos deverão ser gerados
e controlados pela aplicação.

Não permitir que o cliente da API forneça
identidade, autoria ou timestamps internos.

A Capsule Key operacional será obrigatória
para a comercialização real.

Não gerar chaves fictícias para liberar
a publicação administrativa em DEV.

### 4.2 Ciclo de vida completo

Estabelecer os seguintes estados conceituais:

- draft: rascunho.
- published: publicada.
- suspended: novas participações suspensas.
- sales_closed: prazo de participação encerrado.
- opened: abertura realizada.
- closed: ciclo de vida concluído.

A cápsula coletiva possui ciclo de vida
independente dos depósitos individuais.

A cápsula somente poderá atingir closed quando
todos os depósitos e compromissos associados
tiverem concluído seus respectivos ciclos.

Considerar prorrogações, conciliações,
retenções aplicáveis e exclusões autorizadas.

Não utilizar closed como autorização automática
para apagar conteúdo.

### 4.3 Transições conceituais

Transições administrativas:

- draft -> published.
- published -> suspended.
- suspended -> published.
- published -> draft, antes de compromissos.
- suspended -> draft, antes de compromissos.

Transições futuras automatizadas:

- published -> sales_closed.
- suspended -> sales_closed.
- sales_closed -> opened.
- opened -> closed.

A suspensão não deverá impedir a abertura
programada ou os direitos dos titulares
de depósitos existentes.

A falha de notificação não deverá impedir
a abertura automática.

Todas as transições deverão possuir regras
explícitas, autorização e proteção concorrente.

### 4.4 Regras definitivas de edição

Antes de compromissos comerciais, permitir
alterar os dados cadastrais autorizados.

Após o primeiro depósito pago:

- Data de abertura permanentemente bloqueada.
- Exclusão da cápsula proibida no fluxo normal.
- Retorno para rascunho proibido.
- Abertura antecipada ordinária proibida.

Continuar permitindo, conforme estado aplicável:

- Alteração do nome.
- Alteração da descrição.
- Alteração da capa.
- Alteração do preço de novas compras.
- Suspensão de novas vendas.

Alterações de preço não deverão modificar
compras ou compromissos anteriores.

Não permitir alteração da moeda após a
primeira publicação.

Alterações de data e retorno para rascunho,
mesmo antes do primeiro pagamento, deverão
considerar depósitos existentes, transações
pendentes e pagamentos em conciliação.

A ausência de pagamento confirmado não será
isoladamente suficiente para autorizar essas
operações quando houver compromissos em andamento.

### 4.5 Exclusão de cápsulas

A exclusão somente poderá ser considerada
para cápsulas em rascunho, sem depósitos,
transações pendentes ou histórico de
compromissos comerciais.

Exigir autorização administrativa específica,
reautenticação e auditoria.

Não implementar exclusão física neste RF.

Sua implementação deverá ocorrer após definição
do procedimento de verificação de dependências
e limpeza segura dos recursos associados.

## 5. Gerenciamento da imagem de capa

### 5.1 Funcionalidade

Permitir que administradores autorizados:

- Enviem uma imagem de capa.
- Consultem a capa cadastrada.
- Substituam a imagem.
- Removam a imagem de cápsulas em rascunho.

Cápsulas publicadas ou suspensas não poderão
permanecer sem uma capa válida.

Durante a substituição, preservar a capa
anterior até que a nova esteja validada,
armazenada e associada corretamente.

A falha de substituição não deverá deixar
uma cápsula publicada sem imagem disponível.

### 5.2 Validação técnica

Adotar perfil inicial configurável para DEV:

- JPEG.
- PNG.
- WebP estático.
- Tamanho máximo de upload: 5 MiB.
- Limite máximo de dimensões: 4096 x 4096 pixels.
- Limite máximo de pixels decodificados: 16.777.216.

Validar o formato real do arquivo e não somente
a extensão ou Content-Type informado.

Validar:

- Tamanho.
- Formato.
- Dimensões.
- Integridade.
- Capacidade de decodificação.
- Limites de recursos.

Rejeitar SVG, arquivos animados, formatos
não autorizados e imagens corrompidas.

Proteger contra arquivos maliciosos e imagens
especialmente construídas para consumo excessivo
de memória ou processamento.

Utilizar biblioteca consolidada de processamento
ou validação de imagens.

Não implementar decodificadores próprios.

Remover metadados desnecessários, incluindo
informações EXIF potencialmente sensíveis,
por meio de normalização segura da imagem.

Não definir proporção visual definitiva,
estética ou resolução comercial obrigatória.

Essas decisões deverão ser alinhadas futuramente
ao Design Studio.

### 5.3 Armazenamento

Reutilizar a abstração de storage do RF003.

Armazenar os arquivos de capa no storage
de objetos, não no PostgreSQL.

Persistir somente os metadados necessários:

- Identificação interna do objeto.
- Referência ao storage.
- Tipo de conteúdo validado.
- Tamanho.
- Dimensões.
- SHA-256.
- Instante de armazenamento.

Utilizar identificadores de objetos gerados
pela aplicação.

Não confiar em nomes de arquivos fornecidos
pelo administrador como caminhos de storage.

As capas constituem recursos de apresentação
comercial, independentes das memórias privadas.

Não utilizar MASTER, Capsule Keys ou contratos
criptográficos de preservação para as capas.

Manter buckets ou namespaces apropriados,
com permissões restritas à responsabilidade
de cada processo.

Neste RF, utilizar o storage primário para
as imagens de capa no perfil DEV.

A política definitiva de disponibilidade
e redundância das capas será homologada
conforme PD-01 e PD-12.

A recuperação de uma capa não deverá permitir
acesso a vídeos, mensagens ou objetos privados.

### 5.4 Consistência entre banco e storage

Reconhecer que PostgreSQL e S3 não compartilham
uma única transação atômica.

Implementar fluxo seguro de substituição:

1. Validar a imagem.
2. Armazenar utilizando uma nova chave de objeto.
3. Confirmar sua integridade.
4. Revalidar versão e estado da cápsula.
5. Atualizar a referência no PostgreSQL.
6. Registrar auditoria.
7. Tratar a remoção segura da referência anterior.

Não sobrescrever o objeto atualmente associado
à cápsula durante o upload.

Tratar falhas, conflitos concorrentes e resultados
incertos de gravação sem perder a capa vigente.

Registrar objetos órfãos ou operações pendentes
de limpeza para reconciliação segura.

Se houver necessidade de adicionar uma operação
de exclusão ao adaptador S3, limitar seu uso
aos recursos de capa expressamente autorizados.

Não criar uma operação administrativa genérica
capaz de excluir objetos de memórias seladas.

### 5.5 Segurança administrativa

Adicionar permissões específicas para gestão
das imagens de capa.

Exigir sessão administrativa completa com MFA.

Utilizar o controle de versão existente.

Registrar uploads, substituições e remoções
em auditoria administrativa.

Não disponibilizar upload público.

Não disponibilizar listagem genérica de objetos
do storage.

## 6. Implementação do ciclo de vida

### 6.1 Estados implementados neste RF

Implementar fisicamente:

- draft.
- published.
- suspended.

Documentar os estados futuros:

- sales_closed.
- opened.
- closed.

Não permitir entrada nos estados futuros
antes da implementação de seus respectivos
mecanismos e dependências.

Preservar os rascunhos existentes.

### 6.2 Publicação

Permitir publicar somente cápsulas em draft
que satisfaçam o checklist cadastral aprovado.

Exigir:

- Nome válido.
- Descrição não vazia.
- Capa válida e disponível.
- Data de abertura futura.
- Prazo civil de participação ainda disponível.
- Preço positivo.
- Moeda válida.
- Administrador habilitado.
- Permissão específica.
- Reautenticação por senha e TOTP.
- Versão atual da cápsula.

Registrar o instante da primeira publicação.

Preservá-lo durante suspensões, retomadas
e eventuais retornos para rascunho.

Uma nova publicação não deverá sobrescrever
o instante da primeira publicação.

A publicação em DEV não autoriza pagamentos
ou depósitos comerciais reais.

### 6.3 Suspensão

Permitir suspender cápsulas publicadas.

Exigir:

- Permissão específica.
- Reautenticação vinculada à finalidade.
- Motivo obrigatório.
- Versão atual.

Registrar a transição e seu motivo em auditoria.

A suspensão não deverá modificar:

- UUID.
- Data de abertura.
- Autoria.
- Primeira publicação.
- Dados cadastrais não relacionados.

Não implementar cancelamento de depósitos
ou pagamentos como efeito da suspensão.

### 6.4 Retomada

Permitir retomar cápsulas suspensas.

Revalidar todos os requisitos cadastrais
e temporais de publicação.

Exigir autorização, reautenticação
e versão atual.

Impedir retomada quando o prazo de
participação já tiver encerrado.

Registrar o evento em auditoria.

### 6.5 Retorno para rascunho

Permitir retorno de published ou suspended
para draft no perfil DEV/test atual.

Exigir:

- Permissão administrativa específica.
- Reautenticação por senha e TOTP.
- Motivo obrigatório.
- Versão atual.

Preservar o histórico de publicação.

A operação somente será válida enquanto
o sistema não possuir compromissos comerciais
associados à cápsula.

Neste RF, depósitos e pagamentos ainda
não existem.

Documentar essa condição explicitamente.

Quando depósitos e pagamentos forem introduzidos,
a operação deverá permanecer bloqueada até
integrar as verificações de dependências reais.

Não utilizar tabelas fictícias nem valores
fixos que possam permanecer indevidamente
em uma futura operação comercial.

### 6.6 Data de abertura e participação

Respeitar RN-003 e RN-004.

Utilizar America/Sao_Paulo para interpretação
das datas civis.

Determinar a última data civil de participação:

    opening_date - 2 dias

Exemplo:

- Data de abertura: 01/01/2028.
- Último dia de participação: 30/12/2027.

Não permitir publicação ou retomada após
essa última data civil.

Não estabelecer neste RF:

- Instante definitivo de abertura.
- Horário exato de corte das vendas.
- Tratamento de pagamentos em trânsito.

Essas decisões permanecem na PD-14.

Não implementar jobs de encerramento
ou abertura automática.

### 6.7 Edição após publicação

Permitir editar cápsulas publicadas
ou suspensas, conforme as regras aprovadas.

Campos permitidos neste perfil:

- Nome.
- Descrição.
- Imagem de capa.
- Preço.
- Data de abertura, antes de compromissos.

Manter campos obrigatórios completos.

Revalidar o prazo de participação quando
houver alteração da data de abertura.

Exigir reautenticação para alterações
de preço e data.

Não permitir alterar a moeda depois da
primeira publicação, inclusive após
retorno para rascunho.

Não implementar o bloqueio da data baseado
apenas na existência de published_at.

O bloqueio definitivo da data de abertura
deverá ocorrer após o primeiro depósito pago,
respeitando também os compromissos em andamento.

Preparar a integração futura dessa garantia.

Não permitir utilização comercial dessas
operações antes da implementação das
verificações de depósitos e pagamentos.

## 7. Checklist técnico e prontidão comercial

### 7.1 Completude cadastral

Implementar mecanismo reutilizável que avalie
as condições necessárias à publicação
administrativa da cápsula.

Apresentar erros específicos para campos
ausentes ou inválidos.

Não duplicar validações entre controllers,
serviços e models desnecessariamente.

### 7.2 Prontidão comercial

Definir conceitualmente a prontidão comercial
como uma condição independente do estado.

A comercialização real exigirá:

- Cápsula publicada.
- Prazo de participação disponível.
- Capsule Key operacional e validada.
- Storage redundante homologado.
- Processamento de vídeos operacional.
- Criptografia homologada.
- Pagamentos configurados e homologados.
- Banco e workers operacionais.
- Backup e restauração validados.
- Segurança e infraestrutura homologadas.
- Condições jurídicas e financeiras aprovadas.
- Autorização de lançamento.

Não tratar published como autorização
suficiente para receber pagamentos.

A prontidão comercial deverá considerar:

- Condições permanentes de homologação.
- Configurações operacionais vigentes.
- Disponibilidade dos componentes necessários.
- Regras específicas de cada operação.

Não executar testes completos de homologação
a cada publicação.

Não utilizar resultados de monitoramento
como substitutos de homologação.

Falhas temporárias de infraestrutura deverão
bloquear as operações afetadas sem alterar
automaticamente o estado da cápsula.

Neste RF, a disponibilidade comercial
deverá permanecer bloqueada.

Não criar health checks fictícios, chaves
simuladas ou integrações artificiais apenas
para satisfazer o checklist.

## 8. Requisitos técnicos

### 8.1 Persistência

Evoluir a estrutura existente de capsules.

Representar adequadamente:

- Estado.
- Instante da primeira publicação.
- Referência e metadados da capa.
- Controle de concorrência.

O Codex deverá definir se os metadados
da capa justificam tabela própria.

Evitar duplicação desnecessária de dados.

Utilizar migrations incrementais, constraints,
índices e integridade referencial.

Preservar:

- UUID.
- Autoria.
- Dados existentes.
- Registros de auditoria.
- Compatibilidade com o RF011.

Não permitir rollback silencioso que descarte
informações relevantes de publicação.

### 8.2 Concorrência

Reutilizar lock_version e mecanismos
transacionais existentes.

Proteger operações concorrentes envolvendo:

- Edição.
- Publicação.
- Suspensão.
- Retomada.
- Retorno para rascunho.
- Substituição de imagem de capa.
- Consumo de provas administrativas.

Revalidar estado, versão e condições
dentro das operações transacionais.

Impedir sobrescrita silenciosa, transições
incompatíveis e consumo duplicado de provas.

Definir e documentar a estratégia futura
de coordenação entre alteração da cápsula
e confirmação do primeiro pagamento.

Essa garantia deverá utilizar PostgreSQL
como autoridade compartilhada.

Não implementar pagamentos neste requisito.

### 8.3 Autorização

Adicionar permissões específicas para:

- capsules.publish.
- capsules.suspend.
- capsules.resume.
- capsules.unpublish.
- capsules.cover.manage.

Os nomes poderão seguir as convenções
existentes da aplicação.

Preservar a negação por padrão.

Não conceder automaticamente as permissões
a todos os administradores existentes.

Utilizar o provisionamento controlado
do RF010.

### 8.4 Permissões PostgreSQL e storage

Atualizar somente os grants necessários.

Preservar a proteção de:

- UUID.
- Autoria.
- Data original de criação.
- Primeira publicação.
- Dados administrativos.
- Dados privados dos clientes.

Não conceder DELETE sobre capsules.

Proteger as transições de estado contra
edição genérica ou mutações incompatíveis.

Restringir as credenciais S3 administrativas
aos recursos de apresentação necessários.

Não disponibilizar ao processo administrativo
credenciais de acesso irrestrito às memórias.

Não ampliar as permissões da API pública
sem necessidade neste RF.

Atualizar POSTGRESQL_ACCESS.md.

### 8.5 Auditoria

Reutilizar a infraestrutura do RF010.

Registrar:

- Publicação.
- Suspensão.
- Retomada.
- Retorno para rascunho.
- Alterações cadastrais.
- Alterações monetárias.
- Alterações da data de abertura.
- Inclusão, substituição e remoção de capa.

Incluir valores anteriores e posteriores
quando pertinentes, identidade administrativa,
recurso, motivo, instante UTC, versão
e identificador de correlação.

Preservar consistência transacional entre
as operações PostgreSQL e sua auditoria.

Não registrar segredos, credenciais,
provas MFA ou conteúdo binário da imagem.

### 8.6 Contratos HTTP

Implementar operações administrativas
consistentes com os endpoints existentes.

Referência:

    POST   /api/v1/admin/capsules/:id/publish
    POST   /api/v1/admin/capsules/:id/suspend
    POST   /api/v1/admin/capsules/:id/resume
    POST   /api/v1/admin/capsules/:id/unpublish
    PUT    /api/v1/admin/capsules/:id/cover
    GET    /api/v1/admin/capsules/:id/cover
    DELETE /api/v1/admin/capsules/:id/cover

O Codex poderá ajustar os contratos conforme
as convenções existentes.

Atualizar listagem, consulta e edição.

Representar:

- Estado.
- Versão.
- Data da primeira publicação.
- Metadados da capa.
- Última data civil de participação.
- Condições de publicação.

Documentar os limites e formatos de upload.

Preservar autenticação, autorização,
CSRF, Origin e controles HTTP existentes.

Não disponibilizar catálogo público.

## 9. Estratégia de homologação

### 9.1 Princípios aprovados

Manter três níveis de validação:

1. Validação da implementação de cada RF.
2. Homologação progressiva por domínio.
3. Homologação abrangente antes da produção.

Não executar homologação completa
a cada requisito funcional.

Reaproveitar evidências anteriores quando
as garantias correspondentes não tiverem
sido afetadas.

Não confundir evidência DEV com homologação
definitiva de produção.

### 9.2 Ambientes

Preservar a estratégia oficial:

DEV:

- Desenvolvimento e testes automatizados.
- Dados sintéticos.
- Integrações simuladas.

STAGING:

- Homologação integrada.
- Arquitetura representativa da produção.
- Dados sintéticos.
- Integrações em sandbox.
- Testes de segurança, desempenho e recuperação.

PROD:

- Clientes e operações reais.
- Somente versões aprovadas.
- Implantação mediante autorização.

Manter bancos, credenciais, storages e
chaves independentes entre ambientes.

A definição da infraestrutura definitiva
de STAGING e PROD permanece na PD-12.

Não provisionar esses ambientes neste RF.

### 9.3 Marcos de homologação

Adotar os seguintes marcos:

| ID | Domínio | Escopo principal |
| --- | --- | --- |
| H01 | Fundação | Infraestrutura, banco, storage e escalabilidade |
| H02 | Identidade e segurança | Autenticação, recuperação, MFA e isolamento administrativo |
| H03 | Cápsulas | Cadastro, capa, publicação, catálogo, estados e concorrência |
| H04 | Mídia | Upload, processamento, validação e aprovação de vídeos |
| H05 | Pagamentos | Integração financeira, idempotência e conciliação |
| H06 | Preservação | Criptografia, integridade, redundância e recuperação |
| H07 | Abertura | Liberação temporal, titularidade, acesso e encerramento |
| H08 | Plataforma completa | Homologação integrada antes do lançamento |

Esses identificadores representam marcos
de validação, não requisitos funcionais.

Os marcos H01 e H02 já possuem evidências DEV
coletadas nos RFs anteriores.

Registrar referências a essas evidências.

Não declarar os marcos integralmente homologados
sem as validações correspondentes.

O marco H03 será concluído quando seus
componentes e dependências estiverem disponíveis.

### 9.4 Homologação abrangente — F08

A homologação integrada deverá contemplar:

- Segurança da autenticação e autorização.
- Isolamento administrativo.
- Permissões PostgreSQL.
- Privacidade e proteção de dados.
- Segurança de dependências e imagens Docker.
- Integrações externas.
- Criptografia e interoperabilidade.
- Integridade e preservação redundante.
- Proteção contra abertura antecipada.
- Concorrência e consistência financeira.
- Backup e restauração.
- Recuperação de desastres.
- Desempenho e escalabilidade.
- Processamento simultâneo de vídeos.
- Picos de acesso durante aberturas.
- Monitoramento e resposta a falhas.
- Jornada completa dos clientes.
- Exclusão autorizada e verificável.

A homologação deverá incluir ensaios reais
de recuperação de infraestrutura e dados.

Contemplar especialmente:

- PostgreSQL e PITR.
- Perda de storages.
- Perda de VPS.
- Perda das chaves TOTP.
- Restauração dos papéis PostgreSQL.
- Recuperação das chaves operacionais.
- Reconstrução após perda integral da infraestrutura.
- Preservação das garantias de unicidade dos nonces.

Não armazenar a MASTER no ambiente online
para facilitar testes de recuperação.

Não implementar ou executar toda a homologação
como parte do RF012.

### 9.5 Registro das evidências

Criar:

    docs/project/HOMOLOGATION_PLAN.md

Documentar a estratégia aprovada,
os marcos e seus critérios de conclusão.

Para cada marco, manter referência a:

- Funcionalidades contempladas.
- Versão ou commit validado.
- Ambiente de validação.
- Testes executados.
- Evidências disponíveis.
- Pendências.
- Riscos.
- Responsável pela aprovação.
- Situação da homologação.

Distinguir:

- Não iniciado.
- Validação parcial em DEV.
- Em homologação.
- Homologado para o escopo definido.
- Reaberto por alteração relevante.

Uma mudança futura deverá exigir nova
validação somente das garantias afetadas,
salvo necessidade de regressão abrangente.

Preservar o roadmap oficial.

Não substituir a fase F08 pelos marcos
intermediários de desenvolvimento.

## 10. Fora do escopo

Não implementar:

- Catálogo público.
- Depósitos individuais.
- Processamento de vídeos.
- Pagamentos.
- Checkout.
- Histórico financeiro de preços.
- Importação de Capsule Keys.
- Criptografia das memórias.
- Encerramento automático das vendas.
- Abertura automática.
- Exclusão física de cápsulas.
- Prorrogação de acesso.
- Exclusão de memórias.
- Notificações comerciais.
- Frontend.
- Provisionamento de STAGING ou PROD.
- Homologação abrangente F08.

Não resolver unilateralmente PD-01, PD-02,
PD-05, PD-07, PD-08, PD-12, PD-14 ou PD-15.

## 11. Testes e critérios de aceitação

Seguir a estratégia de testes do AGENTS.md.

Implementar e executar testes unitários
e automatizados dos comportamentos novos
e modificados.

Validar especialmente:

- Transições permitidas e proibidas.
- Checklist obrigatório de publicação.
- Upload e validação de imagens.
- Arquivos inválidos ou acima dos limites.
- Substituição segura da capa.
- Preservação da capa anterior em caso de falha.
- Consistência entre storage e PostgreSQL.
- Restrições de edição.
- Primeira publicação imutável.
- Prazo civil de participação.
- Retorno seguro para rascunho.
- Permissões administrativas.
- Reautenticação.
- Concorrência entre operações.
- Atomicidade da auditoria.
- Bloqueio da disponibilidade comercial.

Validar migrations e grants afetados.

Comprovar as operações novas utilizando
a credencial operacional capsule_admin.

Validar as negações pertinentes às
fronteiras públicas e administrativas.

Como este RF introduz gerenciamento de
imagens no storage, executar integração
direcionada com SeaweedFS real.

Comprovar:

- Armazenamento de capa válida.
- Recuperação e integridade.
- Substituição.
- Preservação da capa anterior em falhas.
- Controle de acesso aos objetos.
- Impossibilidade de utilizar as operações
  de capa para acessar objetos privados.

Executar testes de exclusão de objetos
somente se esse mecanismo for introduzido
ou alterado neste RF.

Não repetir integralmente a suíte S3
quando os testes direcionados forem suficientes.

Executar a regressão padrão após estabilizar
as alterações e validações operacionais.

Executar verificações de qualidade e
segurança pertinentes.

Validar dependências novas, caso adicionadas.

Preservar todas as verificações obrigatórias
da CI.

Não repetir homologação completa de MFA,
recuperação, criptografia das cápsulas,
carga ou recuperação de desastres quando
esses mecanismos não forem afetados.

Critérios de aceitação:

- [ ] Gerenciamento administrativo de capas funcional.
- [ ] Imagens validadas e armazenadas com segurança.
- [ ] Substituição preserva a capa vigente em falhas.
- [ ] Publicação exige todos os campos obrigatórios.
- [ ] Estados draft, published e suspended funcionais.
- [ ] Publicação, suspensão, retomada e retorno
      para rascunho protegidos.
- [ ] Data de abertura editável conforme
      as regras anteriores aos compromissos.
- [ ] Primeira publicação preservada.
- [ ] Prazo civil de participação calculado.
- [ ] Concorrência e auditoria protegidas.
- [ ] Permissões operacionais verificadas.
- [ ] Integração direcionada de storage aprovada.
- [ ] Comercialização real permanece bloqueada.
- [ ] Decisões da PD-18 documentadas.
- [ ] Plano de homologação criado.
- [ ] Testes pertinentes e regressão aprovados.
- [ ] Banco, API e documentação sincronizados.

## 12. Atualização da documentação oficial

Consolidar as decisões aprovadas neste RF.

Atualizar as seções pertinentes de:

- docs/project/BUSINESS_RULES.md.
- docs/project/PROJECT_SPECIFICATION.md.
- docs/project/ARCHITECTURE.md.
- docs/project/PENDING_DECISIONS.md.
- docs/project/ROADMAP.md.

Registrar a PD-18 como decidida quanto a:

- Campos obrigatórios.
- Checklist de publicação.
- Estados conceituais.
- Regras de transição.
- Regras de edição.
- Condições de exclusão.
- Concorrência.
- Separação entre publicação e
  disponibilidade comercial.

Distinguir decisão aprovada de
implementação efetivamente concluída.

Os estados e mecanismos futuros deverão
permanecer documentados como implementação
pendente, não como decisão de negócio aberta.

Preservar PD-14 e as demais pendências
que ainda não tenham sido aprovadas.

Criar ADR correspondente às decisões
de publicação e ciclo de vida.

Atualizar schema, catálogo, diagrama,
matriz de permissões e OpenAPI administrativo.

## 13. Backlog técnico

Atualizar:

    docs/project/TECHNICAL_REVIEW_BACKLOG.md

Registrar:

    RT-032 — Limite monetário e interoperabilidade

Classificar como prioridade alta.

Resolver antes da implementação dos pagamentos
e da integração frontend que dependa da
representação monetária definitiva.

Contemplar:

- Limite monetário máximo operacional.
- Precisão entre PostgreSQL, Rails e JavaScript.
- Representação JSON.
- Limites dos provedores financeiros.
- Validações consistentes.
- Testes de valores de fronteira.

Caso o identificador esteja ocupado,
utilizar o próximo disponível.

Não modificar o contrato monetário neste RF.

Preservar RT-023, referente à perda
das chaves de cifragem TOTP.

Registrar a integração futura obrigatória
entre mudanças da data de abertura e
confirmação dos primeiros pagamentos.

Registrar a política definitiva de
armazenamento e disponibilidade das capas.

Manter registrada a pendência das 30
infrações preexistentes de RuboCop
nos scripts de interoperabilidade.

Não modificar contratos criptográficos
para corrigir problemas de formatação.

Não duplicar revisões já existentes.

## 14. Relatório de implementação

Atualizar README e CHANGELOG.

Criar:

    docs/rf/RF012.md

Apresentar:

- Resumo da implementação.
- Estados e transições implementados.
- Campos e condições de publicação.
- Gerenciamento da imagem de capa.
- Decisões técnicas.
- Alterações no banco e na API.
- Permissões PostgreSQL e storage.
- Testes executados e resultados.
- Limitações.
- Validações especializadas postergadas.
- Atualização da PD-18.
- Atualização do plano de homologação.
- Atualização do backlog técnico.
- Checklist de aceitação.

Não declarar testes não executados
como aprovados.

Não declarar funcionalidades futuras
como implementadas.

Não iniciar automaticamente o RF013.