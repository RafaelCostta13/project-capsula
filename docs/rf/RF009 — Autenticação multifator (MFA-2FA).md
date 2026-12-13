# RF009 — Autenticação multifator (MFA/2FA)

## 1. Identificação

- Projeto: Capsule API
- Requisito: RF009
- Dependências: RF005 a RF008
- Versão de referência: 0.9.0
- Ambiente: DEV/test

## 2. Objetivo

Implementar a infraestrutura de autenticação multifator
baseada em TOTP e disponibilizar sua utilização pelos
clientes da Capsule API.

Políticas aprovadas:

- MFA opcional para clientes.
- MFA obrigatório para todos os administradores.
- Manutenção da implementação própria de autenticação.
- Ausência de dependência de provedores OAuth/OIDC.

A aplicação obrigatória do MFA administrativo será
implementada no RF010, juntamente com a autenticação
e o isolamento administrativo.

Não disponibilizar autenticação administrativa neste RF.

## 3. Referências

Seguir o AGENTS.md e consultar a documentação pertinente:

- docs/project/BUSINESS_RULES.md.
- docs/project/SECURITY.md.
- docs/project/PENDING_DECISIONS.md.
- docs/project/TECHNICAL_REVIEW_BACKLOG.md.
- Documentação de autenticação, cadastro e recuperação.
- Relatórios RF005 a RF008.
- RFC 6238 — Time-Based One-Time Password Algorithm.

Observar especialmente RN-015, RN-016 e PD-16.

Utilizar as skills database-documentation e
api-documentation.

## 4. Requisitos funcionais

### 4.1 Configuração do MFA

Permitir que o cliente configure voluntariamente
a autenticação multifator.

Disponibilizar a configuração para:

- Cliente com sessão normal elegível.
- Cliente em contacts_verified com sessão restrita
  válida, exclusivamente no perfil DEV/test.

Exigir senha atual e comprovação recente de controle
de um e-mail verificado, com finalidade específica
para configuração do MFA.

Gerar um segredo TOTP exclusivo utilizando CSPRNG,
com pelo menos 160 bits de entropia.

Fornecer URI otpauth compatível com aplicativos
autenticadores e o segredo em Base32 para configuração
manual.

A geração visual do QR Code poderá ser realizada
posteriormente pelo frontend, sem serviços externos.

Não ativar o MFA apenas pela geração do segredo.

A ativação deverá ocorrer somente após confirmação
de um código TOTP válido.

A configuração pendente deverá:

- Possuir validade limitada.
- Permanecer vinculada à identidade e à sessão.
- Ser armazenada de forma cifrada.
- Ser invalidada quando substituída ou expirada.
- Não modificar a política de autenticação vigente.

Após ativação, não permitir a consulta do segredo
TOTP original pela API.

### 4.2 Login com MFA

Preservar o fluxo existente para clientes sem MFA.

Quando o cliente possuir MFA ativo:

1. Validar as credenciais primárias.
2. Criar um contexto intermediário de autenticação.
3. Exigir TOTP válido ou código de recuperação de MFA.
4. Consumir o contexto intermediário.
5. Emitir a sessão correspondente somente após
   conclusão de todos os fatores.

Aplicar a mesma proteção à retomada cadastral
do RF006 quando o cliente possuir MFA ativo.

O contexto intermediário não poderá conceder acesso
a funcionalidades autenticadas, recuperação de códigos,
configuração de contatos ou operações comerciais.

Preservar a separação entre sessão normal e sessão
restrita de cadastro.

A conclusão do MFA não deverá ativar comercialmente
uma conta em contacts_verified.

### 4.3 Validação TOTP

Utilizar biblioteca consolidada e mantida,
compatível com RFC 6238.

Não implementar o algoritmo TOTP manualmente.

Perfil inicial:

- HMAC-SHA1.
- Seis dígitos.
- Intervalo de 30 segundos.
- Tolerância máxima de um intervalo anterior
  e um intervalo posterior.

Preservar zeros à esquerda.

Utilizar o relógio do servidor.

Registrar o último intervalo TOTP aceito para
cada credencial ativa.

Impedir a reutilização de um intervalo já aceito,
inclusive entre diferentes sessões, operações
e instâncias da API.

A confirmação utilizada na ativação também deverá
ser considerada no controle contra reutilização.

Coordenar validação e consumo pelo PostgreSQL,
sem depender de controles em memória.

### 4.4 Códigos de recuperação de MFA

Após ativação bem-sucedida, gerar um conjunto
de dez códigos independentes de recuperação.

Cada código deverá:

- Possuir pelo menos 128 bits de entropia.
- Ser gerado utilizando CSPRNG.
- Possuir representação adequada para uso manual.
- Ser armazenado somente por digest criptográfico.
- Ser utilizado uma única vez.
- Ser vinculado ao titular e à credencial MFA vigente.

Exibir os códigos somente no momento da geração.

Não permitir sua recuperação posterior em texto puro.

Não enviar códigos por e-mail ou WhatsApp.

Permitir consultar somente a quantidade de códigos
disponíveis.

A utilização de um código de recuperação deverá
exigir também a autenticação primária.

Esses códigos são exclusivos para MFA e não poderão
ser utilizados na recuperação de senha do RF008.

### 4.5 Renovação dos códigos de recuperação

Permitir gerar um novo conjunto mediante:

- Sessão autenticada válida.
- Reautenticação pela senha atual.
- Comprovação adicional mediante TOTP vigente.

Invalidar atomicamente todos os códigos anteriores.

Impedir a renovação utilizando somente uma sessão
existente ou a senha.

Notificar os contatos verificados sobre a operação,
utilizando o mecanismo simulado existente.

### 4.6 Substituição do dispositivo autenticador

Permitir substituir o segredo TOTP mediante:

- Sessão autenticada válida.
- Senha atual.
- TOTP da credencial vigente ou código de
  recuperação MFA ainda não utilizado.
- Confirmação do novo segredo TOTP.

Manter a credencial anterior ativa até que a nova
configuração seja confirmada.

A substituição deverá ocorrer atomicamente,
invalidando a credencial anterior e seus códigos
de recuperação.

Gerar novo conjunto de códigos de recuperação.

Revogar sessões e contextos anteriores.

Impedir que falhas ou abandono da configuração
deixem a conta sem proteção MFA.

A autorização temporária para substituição deverá
estar vinculada à sessão, à finalidade e à credencial
MFA vigente, com expiração e uso único.

### 4.7 Desativação do MFA

Permitir desativação exclusivamente para clientes.

Exigir:

- Sessão autenticada válida.
- Senha atual.
- TOTP válido da credencial vigente.
- Comprovação recente de e-mail verificado com
  finalidade específica para desativação.

Executar atomicamente:

- Desativação da credencial.
- Invalidação dos códigos de recuperação MFA.
- Invalidação dos contextos intermediários.
- Revogação das sessões existentes.
- Registro da operação de segurança.

Exigir nova autenticação após a operação.

Notificar os contatos verificados.

Não permitir desativação utilizando somente
um código de recuperação MFA.

Para administradores, a desativação deverá
ser permanentemente proibida no RF010.

### 4.8 Integração com recuperação de senha

Preservar os métodos implementados no RF008.

A redefinição de senha não deverá:

- Desativar o MFA.
- Alterar o segredo TOTP.
- Gerar novos códigos de recuperação MFA.
- Invalidar a exigência do segundo fator.
- Conceder acesso autenticado automaticamente.

Após recuperação da senha, exigir MFA normalmente
durante o login ou a retomada cadastral.

Revogar também os contextos intermediários de MFA
e autorizações temporárias de operações sensíveis.

Quando o MFA estiver habilitado, exigir comprovação
recente de TOTP para emissão ou substituição do
código pessoal de recuperação do RF008.

Manter independentes os dois mecanismos:

- Código pessoal de recuperação de senha.
- Códigos de recuperação de MFA.

Não implementar recuperação excepcional quando
todos os fatores estiverem indisponíveis.

### 4.9 Alterações sensíveis e sessões

Disponibilizar mecanismo reutilizável de comprovação
recente de MFA para operações sensíveis futuras.

A comprovação deverá ser vinculada à sessão,
identidade, finalidade e credencial vigente.

Não aceitar uma simples indicação enviada pelo
frontend de que o MFA foi validado.

Ao ativar, substituir ou desativar o MFA,
revogar sessões normais, sessões cadastrais
e contextos intermediários anteriores.

Não manter sessões que possam contornar a nova
política de autenticação.

### 4.10 Notificações de segurança

Utilizar a comunicação simulada existente para
registrar notificações relacionadas a:

- Ativação de MFA.
- Desativação de MFA.
- Substituição do dispositivo.
- Renovação dos códigos de recuperação.
- Utilização de código de recuperação MFA.

Adotar envio aos e-mails verificados como
perfil inicial DEV, sujeito à PD-17.

Não incluir segredos, códigos ou credenciais.

Falhas de comunicação posteriores ao commit
não deverão desfazer operações confirmadas.

## 5. Requisitos técnicos

### 5.1 Persistência e proteção criptográfica

Definir a modelagem necessária para representar:

- Credenciais MFA.
- Configurações pendentes.
- Códigos de recuperação.
- Contextos intermediários.
- Autorizações temporárias.
- Consumo de intervalos TOTP.

Utilizar UUIDs, integridade referencial,
constraints e índices apropriados.

A infraestrutura deverá ser reutilizável pelo
RF010, mantendo isolamento entre identidades
de clientes e administradores.

Não criar associações ambíguas que permitam
utilizar uma credencial de um domínio no outro.

Cifrar os segredos TOTP utilizando mecanismo
autenticado consolidado, baseado em AES-256-GCM.

Utilizar chave externa dedicada, independente:

- Da MASTER.
- Das Capsule Keys.
- Dos segredos de sessões.
- Dos segredos de rate limiting.
- Das chaves de verificação e recuperação anteriores.

Vincular a carga cifrada à identidade, credencial
e finalidade para impedir substituição indevida
entre registros.

Não armazenar segredos TOTP em texto puro,
incluindo configurações pendentes.

Não criar criptografia própria.

Documentar a estratégia de gestão da chave,
incluindo dependências de backup, recuperação
e futura rotação.

Falhas de configuração ou decifragem não poderão
resultar em autenticação sem MFA.

### 5.2 Contextos intermediários

Utilizar tokens opacos gerados por CSPRNG,
com pelo menos 256 bits de entropia.

Persistir somente os digests dos tokens.

Adotar inicialmente:

- Validade absoluta de cinco minutos.
- Cinco tentativas por contexto.
- Uso único.
- Cookies dedicados e independentes.
- Proteção CSRF e Origin.
- Invalidação após consumo ou revogação.

Vincular o contexto à versão ou estado vigente
das credenciais primárias e do MFA.

Não permitir reutilização de contextos emitidos
antes de redefinição de senha ou alteração de MFA.

Aplicar rate limiting persistente por identidade,
IP e contexto.

A criação de um novo contexto não deverá reiniciar
os limites acumulados por identidade ou IP.

### 5.3 Concorrência

Coordenar as operações pelo PostgreSQL.

Garantir atomicidade entre:

- Consumo do intervalo TOTP e emissão de sessão.
- Consumo de código de recuperação e emissão de sessão.
- Alteração da credencial MFA e revogação de sessões.
- Renovação e invalidação dos códigos de recuperação.
- Redefinição de senha e invalidação dos contextos.

Preservar a coordenação por lock ou versionamento
de credenciais introduzida no RF008.

Impedir que autenticações concorrentes utilizem
a mesma prova ou emitam sessões válidas com
credenciais já substituídas.

As garantias deverão permanecer válidas entre
diferentes instâncias Rails.

### 5.4 Contratos HTTP

Disponibilizar operações para:

- Consultar o estado do MFA.
- Iniciar configuração.
- Confirmar ativação.
- Concluir login multifator.
- Concluir retomada cadastral multifator.
- Renovar códigos de recuperação.
- Substituir o dispositivo autenticador.
- Desativar MFA.
- Comprovar MFA para operações sensíveis.

O Codex deverá definir os endpoints de forma
consistente com os contratos existentes.

Atualizar o OpenAPI, incluindo a resposta
intermediária de login quando MFA for necessário.

Preservar os controles HTTP dos RFs anteriores.

Aplicar no-store a todas as respostas que
contenham dados de autenticação.

Não incluir segredos em URLs, logs ou
argumentos persistidos de jobs.

### 5.5 Configuração operacional

Externalizar os parâmetros operacionais.

Restringir a disponibilidade deste novo fluxo
aos ambientes DEV/test autorizados.

A configuração não poderá desabilitar silenciosamente
a exigência de MFA de uma identidade que já possua
credencial ativa.

Na indisponibilidade do mecanismo, falhar de
maneira segura.

Manter sincronização confiável do relógio como
requisito operacional.

Integrar a limpeza dos contextos expirados
ao mecanismo de manutenção existente.

Não excluir credenciais MFA ativas nem códigos
vigentes durante a limpeza.

## 6. Fora do escopo

Não implementar:

- Login administrativo.
- Sessões administrativas operacionais.
- Painel administrativo.
- Autorização administrativa.
- Login social.
- OAuth/OIDC.
- MFA por SMS, WhatsApp ou e-mail.
- WebAuthn ou passkeys.
- Recuperação administrativa de MFA.
- Bypass administrativo de MFA.
- Recuperação excepcional sem os fatores exigidos.
- Fornecedores reais de comunicação.
- Interfaces frontend.
- Ativação comercial.

Não resolver unilateralmente as decisões
operacionais pendentes da PD-16.

## 7. Testes e critérios de aceitação

Seguir a estratégia de testes do AGENTS.md.

Implementar testes unitários e automatizados
para os comportamentos adicionados e modificados.

Validar especialmente:

- Compatibilidade TOTP com vetores conhecidos.
- Configuração e confirmação da credencial.
- Login e retomada com e sem MFA.
- Isolamento dos contextos intermediários.
- Expiração, limites e tolerância temporal.
- Proteção contra reutilização de intervalos.
- Consumo concorrente de TOTP e códigos de recuperação.
- Renovação dos códigos de recuperação.
- Substituição segura do dispositivo.
- Desativação e revogação de sessões.
- Recuperação de senha sem bypass de MFA.
- Corridas entre autenticação e alteração de credenciais.
- Separação dos códigos de recuperação RF008 e RF009.
- Proteção dos segredos em banco, logs e respostas.
- Falha segura na ausência da chave de cifragem.
- Preservação dos bloqueios cadastrais e comerciais.

Utilizar PostgreSQL real e conexões independentes
para validar as novas garantias de concorrência.

Utilizar relógio controlado nos testes temporais,
sem depender de esperas reais de 30 segundos.

Validar as migrations e os contratos OpenAPI
adicionados ou modificados.

Executar a regressão padrão e as verificações
de qualidade e segurança pertinentes.

Validar as novas dependências eventualmente
adicionadas para implementação de TOTP.

Não repetir ensaios completos de múltiplas
réplicas quando testes direcionados comprovarem
adequadamente as novas garantias distribuídas.

Executar testes de comunicação assíncrona
proporcionais às alterações realizadas.

Não repetir testes especializados de storage,
Video Lab ou criptografia das cápsulas sem
impacto identificado.

Preservar as verificações obrigatórias da CI.

Critérios de aceitação:

- [ ] MFA opcional funcional para clientes.
- [ ] Login sem MFA preservado para clientes
      que não o habilitaram.
- [ ] Segundo fator obrigatório quando habilitado.
- [ ] TOTP interoperável e protegido contra reuso.
- [ ] Segredos armazenados de forma cifrada.
- [ ] Códigos de recuperação protegidos e de uso único.
- [ ] Substituição segura do dispositivo.
- [ ] Desativação protegida e restrita aos clientes.
- [ ] Recuperação de senha sem remoção de MFA.
- [ ] Concorrência e revogação protegidas.
- [ ] Ausência de exposição de segredos.
- [ ] Infraestrutura preparada para MFA administrativo.
- [ ] Nenhum login administrativo disponibilizado.
- [ ] Testes pertinentes e regressão aprovados.
- [ ] Documentação sincronizada.

## 8. Documentação e relatório

Atualizar a documentação do banco, OpenAPI,
segurança e operação DEV utilizando as skills
pertinentes.

Registrar em ADR:

- Manutenção da autenticação própria.
- Alternativas OAuth/OIDC avaliadas e não adotadas.
- MFA opcional para clientes.
- MFA obrigatório para administradores.
- Escolha de TOTP.
- Proteção e recuperação das credenciais MFA.
- Limites e decisões provisórias de DEV.

Atualizar o TECHNICAL_REVIEW_BACKLOG.md,
preservando os registros existentes.

Registrar, quando ainda não contemplados:

- Gestão, backup e rotação da chave de cifragem TOTP.
- Sincronização e monitoramento do relógio.
- Recuperação excepcional de MFA.
- Avaliação futura de autenticação resistente
  a phishing.
- Compatibilidade de versões durante implantação.
- Procedimento de provisionamento administrativo.

Não resolver antecipadamente itens sem impacto
direto neste requisito.

Atualizar README e CHANGELOG.

Criar:

    docs/rf/RF009.md

Apresentar resumo da implementação, decisões,
alterações, testes executados, resultados,
limitações, validações postergadas e checklist
de aceitação.

Não declarar validações não executadas como aprovadas.

Não iniciar automaticamente o RF010.