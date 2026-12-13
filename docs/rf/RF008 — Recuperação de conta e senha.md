# RF008 — Recuperação de conta e senha

## 1. Identificação

- Projeto: Capsule API
- Requisito: RF008
- Dependências: RF005, RF006 e RF007
- Versão de referência: 0.8.0
- Ambiente: DEV/test

## 2. Objetivo

Implementar a recuperação segura de senha mediante
comprovação de controle dos contatos verificados
e utilização de código de recuperação de uso único.

Preservar a identidade permanente do cliente,
seus contatos, depósitos futuros e demais vínculos.

A recuperação de senha não deverá permitir:

- Ativação indevida da conta.
- Alteração de titularidade.
- Substituição de contatos.
- Remoção ou bypass de MFA.
- Acesso automático às funcionalidades comerciais.

## 3. Referências

Seguir o AGENTS.md, incluindo a estratégia de
testes baseada em impacto e risco.

Consultar as seções pertinentes de:

- docs/project/BUSINESS_RULES.md.
- docs/project/SECURITY.md.
- docs/project/PENDING_DECISIONS.md.
- docs/security/AUTHENTICATION.md.
- docs/security/REGISTRATION_SECURITY.md.
- docs/security/CONTACT_VERIFICATION.md.
- docs/rf/RF005.md.
- docs/rf/RF006.md.
- docs/rf/RF007.md.

Observar especialmente:

- RN-014: identidade e requisitos cadastrais.
- RN-015: autenticação e recuperação.
- RN-016: alterações sensíveis.
- RN-024: canais de comunicação.
- RN-026 e RN-027: privacidade e minimização.
- PD-04: fornecedores de comunicação.
- PD-16: recuperação e segurança das contas.
- PD-17: política de notificações.

Utilizar as skills database-documentation
e api-documentation.

As políticas operacionais propostas neste RF
são referências DEV, não decisões definitivas
de produção.

## 4. Requisitos funcionais

### 4.1 Solicitação de recuperação

Permitir iniciar recuperação mediante informação
de um e-mail associado à conta.

A resposta inicial deverá ser genérica,
independentemente da existência ou elegibilidade
da identidade informada.

Não revelar:

- Existência da conta.
- Quantidade de contatos.
- Outros endereços de e-mail.
- Número de WhatsApp.
- Estado de verificação dos contatos.
- Existência de código de recuperação.
- Informações administrativas.

Não disponibilizar uma lista de contatos,
mesmo mascarados, antes de comprovação adequada
da identidade.

Aplicar controles de abuso antes de qualquer
operação computacionalmente dispendiosa.

### 4.2 Elegibilidade

Permitir recuperação somente para identidades
que possuam credencial configurada e satisfaçam
os requisitos de segurança aplicáveis.

O estado contacts_verified poderá participar
do fluxo restrito de recuperação DEV.

Preservar a compatibilidade com identidades
sintéticas elegíveis do RF005.

Contas parcialmente cadastradas e sem fatores
suficientes não deverão utilizar recuperação
simplificada como forma de assumir identidade.

A recuperação não deverá modificar:

- registration_status.
- registration_completed_at.
- adult_declared_at.
- verified_at dos contatos.
- UUID do usuário.

Não implementar ativação comercial.

### 4.3 Métodos de recuperação

Adotar dois perfis iniciais DEV:

Método A:

- Comprovação de controle de dois e-mails
  verificados distintos da mesma conta.

Método B:

- Comprovação de controle de um e-mail verificado.
- Apresentação de código de recuperação válido
  e ainda não utilizado.

Não permitir redefinição utilizando somente:

- Um e-mail.
- WhatsApp.
- Código de recuperação isolado.
- Nome.
- UUID.
- Dados cadastrais conhecidos.

A escolha desses fatores constitui proposta
técnica DEV vinculada à PD-16.

Não implementar recuperação excepcional sem
acesso aos fatores exigidos.

### 4.4 Comprovação dos e-mails

Reutilizar os mecanismos seguros introduzidos
no RF007 para geração e entrega simulada.

Cada desafio deverá possuir finalidade exclusiva
de recuperação de senha.

Não aceitar códigos de verificação cadastral
como códigos de recuperação.

Cada comprovação deverá estar vinculada:

- À solicitação de recuperação.
- Ao usuário correspondente.
- Ao contato verificado específico.
- À versão ou identidade corrente do contato.
- À finalidade da operação.

Impedir que o mesmo endereço seja utilizado
para satisfazer os dois fatores do método A.

Para o segundo e-mail, exigir que o solicitante
informe o endereço, sem revelar os contatos
restantes da conta.

Não enviar códigos para contatos não verificados
ou destinatários arbitrários.

### 4.5 Código de recuperação

Implementar a emissão e utilização de código
de recuperação pessoal de alta entropia.

Utilizar:

- CSPRNG.
- Pelo menos 128 bits de entropia.
- Representação adequada para armazenamento
  seguro pelo cliente.
- Digest criptográfico para persistência.
- Uso único.

O código deverá ser disponibilizado somente
no momento de sua emissão.

Não armazenar o código original no PostgreSQL.

Não enviar o código de recuperação permanente
por e-mail ou WhatsApp.

Não registrar seu valor em logs.

Não permitir sua recuperação em texto puro
por operadores ou pela administração.

Permitir somente um código vigente por usuário
neste perfil inicial.

A emissão de um substituto deverá invalidar
o código anterior.

### 4.6 Emissão do código de recuperação

Permitir emissão para:

- Cliente autenticado e elegível do RF005.
- Cliente com sessão restrita válida no estado
  contacts_verified, exclusivamente em DEV/test.

Exigir reautenticação por senha e uma comprovação
recente de controle de e-mail verificado.

A comprovação deverá possuir finalidade exclusiva
de emissão de código de recuperação.

Aplicar CSRF, Origin, rate limiting e no-store.

Não permitir emissão apenas mediante conhecimento
do UUID, e-mail ou senha sem o contexto adicional.

Não criar tarefas administrativas genéricas
capazes de gerar códigos em nome de clientes.

Preparar o contrato para exigir MFA quando
esse mecanismo for implementado no RF009.

Não confundir este código com futuros códigos
de recuperação específicos de MFA.

### 4.7 Sessão restrita de recuperação

Utilizar contexto temporário e independente
das sessões normais e das sessões de cadastro.

O contexto deverá permitir exclusivamente:

- Solicitar desafios de recuperação.
- Comprovar os fatores exigidos.
- Concluir a redefinição de senha.

Utilizar token opaco de alta entropia,
persistindo somente seu digest.

Preservar proteção de cookies, CSRF, Origin,
expiração e revogação conforme RF005 e RF006.

Não conceder acesso a:

- /auth/me.
- Cadastro de contatos.
- Emissão de código de recuperação permanente.
- Administração.
- Funcionalidades comerciais.

Não expor tokens de recuperação em URLs.

### 4.8 Redefinição de senha

Permitir definir nova senha somente após
comprovação dos fatores exigidos.

Reutilizar a política BCrypt do RF005.

Executar de maneira atômica:

1. Revalidar identidade e fatores comprovados.
2. Revalidar a validade da solicitação.
3. Atualizar password_digest.
4. Consumir o código de recuperação permanente,
   quando utilizado.
5. Encerrar a solicitação corrente.
6. Invalidar outras solicitações de recuperação.
7. Revogar todas as sessões normais do cliente.
8. Revogar todas as sessões restritas de cadastro.
9. Invalidar o código de recuperação anterior,
   mesmo quando não utilizado neste fluxo.
10. Registrar a operação de segurança necessária.

Não emitir sessão normal automaticamente.

Não modificar contatos ou estados cadastrais.

Após recuperação, o cliente deverá utilizar
o fluxo de autenticação ou retomada aplicável.

A emissão de novo código de recuperação deverá
seguir novamente os controles de segurança.

### 4.9 Notificação de segurança

Após redefinição bem-sucedida, registrar a intenção
de envio de notificação de segurança por e-mail.

Utilizar o adaptador simulado existente.

Não incluir na notificação:

- Senha anterior.
- Nova senha.
- Tokens.
- Código de recuperação.
- Conteúdo de memórias.

Registrar a intenção de notificação de forma
consistente com a transação de recuperação.

Falha de entrega não deverá desfazer uma
alteração de senha já confirmada.

Não afirmar que houve entrega real em DEV.

O envio para todos os e-mails verificados
constitui proposta deste perfil DEV.

Preservar PD-04 e PD-17.

## 5. Requisitos técnicos

### 5.1 Persistência

Implementar as estruturas necessárias para:

- Solicitações de recuperação.
- Comprovações temporárias de fatores.
- Códigos pessoais de recuperação.
- Expiração, revogação e consumo.

O Codex deverá definir a modelagem mais simples
compatível com os mecanismos existentes.

Reutilizar a infraestrutura do RF007 quando
possível, mantendo finalidades explicitamente
separadas.

Não enfraquecer as constraints existentes para
permitir reutilização indiscriminada.

Utilizar migrations incrementais, UUID,
integridade referencial e índices apropriados.

Não armazenar segredos desprotegidos.

### 5.2 Parâmetros DEV

Adotar inicialmente:

- Código temporário por e-mail: seis dígitos.
- Validade do código temporário: 10 minutos.
- Máximo de cinco tentativas por código.
- Intervalo mínimo de reenvio: 60 segundos.
- Máximo de cinco emissões por contato em uma hora.
- Validade absoluta da recuperação: 30 minutos.
- Código permanente: uso único, revogável e
  substituível mediante controles de segurança.

A validade da comprovação de cada fator não
deverá ultrapassar a validade da solicitação.

Externalizar os parâmetros operacionais.

Reutilizar HMAC-SHA256 para proteção de códigos
temporários de baixa entropia.

Separar finalidades criptográficas e não utilizar
MASTER ou Capsule Keys.

Aplicar limites complementares por IP, identidade,
contato e solicitação.

O reenvio não deverá reiniciar limites acumulados.

### 5.3 Concorrência e revogação

Coordenar as operações de recuperação utilizando
transações e locks apropriados no PostgreSQL.

Impedir:

- Consumo simultâneo do mesmo código.
- Redefinições concorrentes a partir da mesma
  comprovação.
- Utilização de fatores posteriormente invalidados.
- Reativação de sessões revogadas.
- Utilização de código de recuperação substituído.
- Emissão de novas sessões utilizando uma
  credencial anterior durante a redefinição.

Revisar a coordenação com os fluxos de autenticação
e retomada existentes, especialmente entre a
verificação da senha e a persistência da sessão.

Uma autenticação iniciada com a senha anterior
não poderá criar uma sessão válida depois que
a recuperação tiver sido confirmada.

Utilizar versionamento de credenciais, bloqueio
ou outro mecanismo consistente para essa garantia.

Não depender de locks em memória.

### 5.4 Endpoints

Estrutura de referência:

    POST /api/v1/auth/recovery
    POST /api/v1/auth/recovery/challenges
    POST /api/v1/auth/recovery/challenges/:id/confirm
    POST /api/v1/auth/recovery/complete

Disponibilizar também a operação necessária
para emissão ou substituição do código pessoal
de recuperação.

A nomenclatura final poderá ser ajustada
para manter consistência com a API existente.

Documentar os contratos completos no OpenAPI.

Aplicar:

- Limites de entrada.
- Proteção contra enumeração.
- Rate limiting.
- Respostas no-store.
- CSRF e CORS pertinentes.
- Erros genéricos de segurança.
- Separação de sessões.
- Filtragem de logs.

A resposta inicial e o comportamento observável
não deverão fornecer desnecessariamente informações
sobre a existência ou elegibilidade da conta.

### 5.5 Comunicação assíncrona

Reutilizar Solid Queue e a interface de comunicação
simulada do RF007.

Preservar as garantias de:

- Ausência de códigos em texto puro nos jobs.
- Proteção das cargas temporárias.
- Expiração.
- Invalidação.
- Retries limitados.
- Ausência de destinatários arbitrários.
- Descarte de cargas temporárias.

Não introduzir fornecedor externo.

Integrar a limpeza de registros técnicos
ao mecanismo de manutenção existente.

Não excluir contas ou contatos durante a limpeza.

## 6. Fora do escopo

Não implementar:

- Recuperação sem acesso aos fatores exigidos.
- Recuperação administrativa de clientes.
- Recuperação por CPF ou biometria.
- Substituição de contatos verificados.
- Recuperação por WhatsApp.
- TOTP.
- Recuperação ou desativação de MFA.
- Login administrativo.
- Ativação comercial.
- Fornecedores reais de comunicação.
- Exclusão de contas abandonadas.
- Transferência de contatos entre contas.

Não ratificar definitivamente PD-04, PD-07,
PD-12, PD-16 ou PD-17.

Manter os mecanismos deste RF restritos
aos ambientes DEV/test autorizados.

## 7. Testes e critérios de aceitação

Seguir a política de testes do AGENTS.md.

Implementar testes unitários e automatizados
dos comportamentos adicionados ou modificados.

Dar atenção especial aos seguintes riscos:

- Recuperação com dois contatos distintos.
- Recuperação com e-mail e código pessoal.
- Insuficiência dos fatores exigidos.
- Utilização de contatos de outra conta.
- Reutilização ou substituição de códigos.
- Separação entre finalidades dos desafios.
- Expiração, revogação e limites de tentativas.
- Enumeração de contas.
- Emissão indevida de códigos pessoais.
- Exposição de credenciais e dados sensíveis.
- Consumo concorrente dos fatores.
- Atomicidade da redefinição.
- Revogação de sessões anteriores.
- Corrida entre autenticação e redefinição
  utilizando a senha anterior.
- Falha na notificação de segurança.
- Preservação dos estados cadastrais.
- Ausência de ativação automática.

Validar a concorrência utilizando PostgreSQL real
e conexões independentes.

Validar as migrations e os contratos HTTP afetados.

Executar a regressão padrão antes de concluir.

Executar validações específicas de segurança
e processamento assíncrono conforme o impacto.

Não repetir ensaios completos de múltiplas réplicas
quando testes mais simples comprovarem as garantias
distribuídas necessárias.

Não exigir testes de SeaweedFS, Video Lab,
criptografia das cápsulas ou carga sem impacto
técnico identificado.

Preservar as verificações obrigatórias da CI.

Critérios de aceitação:

- [ ] Recuperação funcional pelos métodos autorizados.
- [ ] Código pessoal protegido e de uso único.
- [ ] Fatores temporários protegidos e independentes.
- [ ] Redefinição transacional da senha.
- [ ] Revogação das sessões anteriores.
- [ ] Credenciais antigas não permitem novas sessões.
- [ ] Nenhuma alteração indevida de contatos.
- [ ] Nenhum bypass de MFA ou ativação comercial.
- [ ] Comunicação simulada funcional.
- [ ] Testes pertinentes e regressão aprovados.
- [ ] Documentação do banco e API sincronizadas.

## 8. Registro de revisão técnica

Criar:

    docs/project/TECHNICAL_REVIEW_BACKLOG.md

Registrar os seguintes pontos de revisão acumulados.

| ID | Revisão | Momento |
| --- | --- | --- |
| RT-001 | Imutabilidade dos UUIDs no PostgreSQL | Antes da integração criptográfica |
| RT-002 | Limite técnico de 64 MiB por objeto | Após Video Lab |
| RT-003 | Proteção contra sobrescrita de objetos selados | Preservação |
| RT-004 | Reconciliação de gravações S3 incertas | Redundância |
| RT-005 | Limpeza de arquivos temporários após falhas abruptas | Processamento de mídia |
| RT-006 | Capacidade computacional do BCrypt | Homologação de desempenho |
| RT-007 | Senhas comuns ou comprometidas | Homologação de segurança |
| RT-008 | Rate limiting e fronteiras das janelas fixas | Antes da exposição pública |
| RT-009 | Reservas abandonadas ou abusivas de e-mails | Antes do cadastro público |
| RT-010 | Segregação de credenciais PostgreSQL | RF010 |
| RT-011 | Locks durante chamadas de comunicação | Integração de fornecedores |
| RT-012 | Idempotência e resultados incertos de envio | Integração de fornecedores |
| RT-013 | Rotação de chaves HMAC e cargas cifradas | Gestão de segredos |
| RT-014 | Compatibilidade de versões e rollback | Homologação de implantação |
| RT-015 | Privacidade dos logs Rails e PostgreSQL | Homologação de infraestrutura |
| RT-016 | Divergência documental da PD-21 | Antes da recuperação criptográfica |
| RT-017 | Auditoria das imagens Docker | Homologação de segurança |
| RT-018 | Validação hospedada do GitHub Actions | Próximo marco de integração |
| RT-019 | Carga e alta disponibilidade | Homologação |
| RT-020 | Testes abrangentes de segurança | Antes da produção |

Cada item deverá possuir:

- Identificador permanente.
- Descrição.
- RF de origem, quando identificável.
- Risco ou limitação.
- Momento de revisão.
- Estado inicialmente pendente.
- Evidência de resolução, quando disponível.

Não implementar a resolução desses itens
como parte do RF008, salvo quando alguma
questão afetar diretamente a segurança deste RF.

Não tratar o backlog técnico como substituto
do PENDING_DECISIONS.md.

Adicionar referência ao backlog no README
e, se necessário, uma instrução breve no AGENTS.md
para sua manutenção ao longo dos próximos RFs.

## 9. Documentação e relatório

Utilizar as skills pertinentes para atualizar
a documentação do banco e dos endpoints.

Documentar:

- Métodos de recuperação.
- Modelo de ameaças e limitações.
- Ciclo de vida dos códigos.
- Revogação de sessões.
- Configurações DEV.
- Comunicação simulada.
- Dependências futuras de MFA.

Registrar as decisões técnicas no ADR correspondente.

Atualizar README e CHANGELOG.

Criar:

    docs/rf/RF008.md

Apresentar resumo da implementação, alterações,
decisões técnicas, testes executados, resultados,
limitações, validações postergadas e critérios
de aceitação.

Registrar novos pontos de revisão técnica
no TECHNICAL_REVIEW_BACKLOG.md.

Não declarar validações não executadas como aprovadas.

Não iniciar automaticamente o RF009.