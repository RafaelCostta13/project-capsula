# RF007 — Verificação de e-mails e WhatsApp

## 1. Identificação

- Projeto: Capsule API
- Requisito: RF007
- Dependências: RF005 e RF006
- Versão de referência: 0.7.0
- Ambiente: DEV/test

## 2. Objetivo

Implementar a verificação individual dos e-mails e do
WhatsApp cadastrados pelo cliente, utilizando códigos
temporários de uso único e comunicação simulada.

Permitir a conclusão da etapa de verificação cadastral,
sem liberar a ativação comercial definitiva da conta.

## 3. Referências

Seguir as diretrizes do AGENTS.md e consultar as seções
pertinentes de:

- BUSINESS_RULES.md: RN-014, RN-015, RN-016 e RN-024.
- SECURITY.md.
- PENDING_DECISIONS.md: PD-04, PD-07, PD-16 e PD-17.
- docs/security/AUTHENTICATION.md.
- docs/security/REGISTRATION_SECURITY.md.
- docs/rf/RF005.md.
- docs/rf/RF006.md.

Utilizar as skills database-documentation e
api-documentation.

Preservar a arquitetura e os contratos existentes.

## 4. Requisitos funcionais

### 4.1 Solicitação de verificação

Permitir que o cliente, utilizando uma sessão restrita
de cadastro válida, solicite um código para cada e-mail
e para o WhatsApp associado à sua própria conta.

O destinatário deverá ser determinado pelo contato
persistido no banco, nunca por um endereço ou número
arbitrário fornecido na solicitação.

Cada contato deverá possuir verificação independente.

Não permitir solicitação para contatos de terceiros
ou contatos já verificados.

### 4.2 Código de verificação

Adotar o seguinte perfil inicial configurável para DEV:

- Código numérico de seis dígitos gerado por CSPRNG.
- Validade de 10 minutos.
- Máximo de cinco tentativas por código.
- Intervalo mínimo de 60 segundos entre envios.
- Máximo de cinco envios por contato em uma hora.
- Uso único.

Preservar zeros à esquerda.

Persistir somente HMAC-SHA256 do código, utilizando
segredo externo específico para essa finalidade.

Vincular criptograficamente o código ao desafio,
contato, identidade e finalidade da verificação.

Não utilizar SHA-256 simples para proteger códigos
numéricos de baixa entropia.

Não reutilizar segredos das sessões, do rate limiting
ou da criptografia das cápsulas.

### 4.3 Reenvio

Permitir reenvio respeitando os limites definidos.

Cada reenvio deverá gerar um novo desafio e invalidar
o código anterior do respectivo contato.

O reenvio não deverá reiniciar os limites acumulados
de abuso por contato, usuário ou IP.

### 4.4 Confirmação

Ao receber um código, validar:

- Sessão restrita e titularidade cadastral.
- Identidade e versão corrente do contato.
- Finalidade do desafio.
- Validade temporal.
- Limite de tentativas.
- Ausência de consumo ou revogação anterior.
- Correspondência criptográfica do código.

Consumir o desafio e atualizar verified_at utilizando
uma única transação PostgreSQL.

Utilizar comparação segura dos digests.

Não aceitar verified_at fornecido pelo cliente.

### 4.5 Alteração de contatos

Integrar a verificação ao fluxo de correção do RF006.

Invalidar os desafios associados aos contatos
removidos ou substituídos.

Um código emitido para um endereço ou número anterior
não poderá verificar seu substituto, mesmo quando
o registro original mantiver o mesmo UUID.

Preservar a proteção dos contatos já verificados.

### 4.6 Conclusão da verificação cadastral

Considerar a etapa concluída somente quando:

- Todos os e-mails cadastrados estiverem verificados.
- Existirem entre dois e cinco e-mails.
- O WhatsApp corrente estiver verificado.
- A declaração de maioridade estiver registrada.
- A credencial de senha estiver configurada.

Registrar um estado explícito de conclusão da
verificação, distinto da ativação comercial.

Estado de referência:

    contacts_verified

Atualizar a consulta do cadastro para apresentar
o progresso individual dos contatos e o estado geral.

Preservar a continuidade da sessão restrita quando
necessário para os próximos passos do cadastro.

Não emitir sessão normal automaticamente.

Atualizar a elegibilidade do RF005 para garantir
que o novo estado não contorne o bloqueio comercial.

Os aceites jurídicos e demais condições definitivas
de ativação continuam pendentes.

### 4.7 Reservas de e-mails

Preservar a unicidade global dos e-mails e reconhecer
o risco de reservas abusivas por contatos não verificados.

A expiração de um desafio não deverá liberar
automaticamente o endereço cadastrado.

Não excluir contas abandonadas nem transferir
contatos entre contas neste requisito.

Documentar a necessidade de uma política segura
de expiração, recuperação e liberação de reservas
antes da disponibilização pública do cadastro.

Manter o fluxo restrito ao ambiente DEV/test.

## 5. Requisitos técnicos

### 5.1 Persistência

Criar a estrutura necessária para armazenar os
desafios de verificação e seus ciclos de vida.

Nome de referência:

    contact_verification_challenges

Representar:

- Identidade do desafio.
- Usuário e contato associados.
- Canal e finalidade.
- Digest do código.
- Identidade ou versão do destinatário.
- Instante de emissão e expiração.
- Tentativas realizadas.
- Consumo e revogação.

Utilizar UUID, integridade referencial, constraints
e índices adequados.

Não armazenar códigos em texto puro.

O Codex poderá definir a modelagem física mais
apropriada, respeitando a arquitetura existente.

### 5.2 Comunicação simulada

Implementar uma interface independente dos futuros
fornecedores de comunicação.

Preparar os canais:

- E-mail.
- WhatsApp.

Utilizar adaptadores simulados em DEV/test.

Utilizar Solid Queue para o processamento assíncrono
dos envios, quando aplicável.

Garantir que:

- Códigos não sejam incluídos em texto puro nos
  argumentos persistidos dos jobs.
- Códigos não apareçam em logs, respostas HTTP
  ou registros de diagnóstico.
- Jobs atrasados não enviem desafios expirados
  ou invalidados.
- Retries não criem novos desafios indevidamente.
- Falhas de envio não sejam consideradas sucesso.

Caso seja necessário transportar temporariamente
o código para processamento assíncrono, utilizar
mecanismo protegido de armazenamento e transporte,
com expiração e descarte após utilização.

Não implementar criptografia própria para essa tarefa
nem reutilizar as chaves criptográficas das cápsulas.

Priorizar uma solução simples, segura e documentada.

O adaptador de testes deverá permitir capturar os
códigos sintéticos de maneira controlada, sem criar
endpoints públicos de consulta de códigos.

Não enviar mensagens reais.

### 5.3 Endpoints

Implementar os endpoints de referência:

    POST /api/v1/registration/verifications
    POST /api/v1/registration/verifications/:id/confirm

O primeiro deverá solicitar ou reenviar uma verificação.

O segundo deverá confirmar o código de um desafio.

Reutilizar:

    GET /api/v1/registration/me

para consultar o progresso cadastral.

Aplicar os controles de sessão restrita, titularidade,
CSRF, CORS, privacidade e no-store estabelecidos
nos RFs anteriores.

Ajustar o contrato OpenAPI.

### 5.4 Segurança e concorrência

Reutilizar o rate limiting persistente do RF005,
com escopos independentes para verificação.

Estabelecer limites complementares por contato,
usuário e IP, documentando os valores DEV adotados.

Garantir atomicidade para:

- Reserva de tentativas.
- Emissão e substituição de desafios.
- Consumo de códigos.
- Atualização de verified_at.
- Conclusão da verificação cadastral.
- Invalidação após alteração de contatos.

Operações concorrentes não poderão consumir o mesmo
código duas vezes ou verificar um destinatário antigo.

Utilizar o PostgreSQL como autoridade compartilhada.

Integrar a limpeza dos desafios expirados ao mecanismo
de manutenção existente, com retenção técnica
configurável e sem exclusão de contas ou contatos.

Preservar o funcionamento sem SeaweedFS.

## 6. Fora do escopo

Não implementar:

- Fornecedores reais de e-mail ou WhatsApp.
- SMTP ou integração com Meta WhatsApp.
- Envio de mensagens reais.
- Recuperação de senha ou conta.
- Alteração de contatos verificados.
- TOTP ou autenticação multifator.
- Login administrativo.
- Ativação comercial definitiva.
- Aceites jurídicos fictícios.
- Exclusão automática de cadastros.
- Transferência de e-mails entre contas.

Não resolver unilateralmente PD-04, PD-07,
PD-12, PD-16 ou PD-17.

## 7. Testes e critérios de aceitação

Seguir a estratégia de testes definida no AGENTS.md.

Implementar e executar os testes unitários e
automatizados pertinentes, contemplando:

- Emissão, confirmação e reenvio de códigos.
- Códigos incorretos, expirados, consumidos e revogados.
- Limites de tentativas e solicitações.
- Isolamento entre contatos e usuários.
- Proteção contra reutilização de códigos.
- Invalidação após substituição de contatos.
- Consumo concorrente e atomicidade no PostgreSQL.
- Comunicação simulada e tratamento de falhas de jobs.
- Ausência de códigos e segredos em logs e persistência
  desprotegida.
- Conclusão da verificação sem liberação comercial.
- Preservação da segurança das sessões do RF006.

Validar as migrations introduzidas, a integridade
referencial e o contrato OpenAPI atualizado.

Executar a regressão padrão e as verificações
de qualidade e segurança pertinentes.

Não repetir integralmente os ensaios de infraestrutura
com múltiplos containers quando os testes concorrentes
com PostgreSQL real comprovarem as novas garantias.

Executar validações adicionais entre réplicas somente
se forem necessárias para comprovar comportamentos
distribuídos introduzidos ou modificados.

Não exigir testes reais de SeaweedFS, interoperabilidade
criptográfica das cápsulas, carga ou recuperação de
desastres, salvo impacto efetivamente identificado.

Preservar as verificações obrigatórias da CI.

O RF será aceito quando:

- [ ] Todos os contatos puderem ser verificados individualmente.
- [ ] Códigos forem temporários, protegidos e de uso único.
- [ ] Reenvios e tentativas forem limitados.
- [ ] Desafios anteriores forem invalidados corretamente.
- [ ] Concorrência e titularidade estiverem protegidas.
- [ ] Comunicação simulada estiver funcional.
- [ ] Segredos não forem expostos.
- [ ] A conclusão cadastral estiver registrada.
- [ ] A ativação comercial continuar bloqueada.
- [ ] Testes pertinentes e regressão estiverem aprovados.
- [ ] Banco, OpenAPI e documentação estiverem sincronizados.
- [ ] Nenhuma integração externa real tiver sido criada.

## 8. Documentação e relatório

Utilizar as skills existentes para atualizar a
documentação do banco de dados e dos endpoints.

Documentar o mecanismo de verificação, as configurações
DEV, os adaptadores simulados, as garantias de segurança
e as limitações operacionais.

Registrar as decisões relevantes no ADR correspondente.

Atualizar README e CHANGELOG conforme necessidade.

Criar:

    docs/rf/RF007.md

Apresentar:

- Resumo da implementação.
- Arquitetura e decisões técnicas.
- Alterações no banco e na API.
- Arquivos criados e modificados.
- Testes executados e resultados.
- Validações especializadas postergadas e justificativas.
- Limitações e riscos.
- Decisões pendentes.
- Checklist de aceitação.

Não declarar testes não executados como aprovados.

Não iniciar automaticamente o RF008.