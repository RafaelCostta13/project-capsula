# RF005 — Fundação de autenticação e segurança

## 1. Identificação

- Projeto: Capsule API
- Repositório: capsule-api
- Requisito: RF005
- Título: Fundação de autenticação e segurança
- Dependências: RF001, RF002, RF003 e RF004
- Versão de referência: 0.5.0
- Ambiente de implementação e validação: DEV

## 2. Objetivo

Implementar a fundação de autenticação e segurança
da Capsule API, contemplando:

- Armazenamento seguro de senhas.
- Autenticação de clientes.
- Identificação do usuário autenticado.
- Gerenciamento de sessões.
- Expiração de sessões.
- Revogação de sessões.
- Logout.
- Proteção contra tentativas abusivas.
- Proteção contra CSRF.
- Separação dos domínios de autenticação.
- Compatibilidade com escalabilidade horizontal.

Preparar internamente o domínio de autenticação
administrativa, sem disponibilizar login administrativo
antes da implementação do segundo fator obrigatório
e do isolamento da API privada.

Não implementar o fluxo completo de cadastro,
verificação de contatos ou recuperação de conta.

## 3. Documentação de referência

Consultar as seções pertinentes de:

- AGENTS.md.
- README.md.
- docs/project/PROJECT_SPECIFICATION.md.
- docs/project/ARCHITECTURE.md.
- docs/project/BUSINESS_RULES.md.
- docs/project/SECURITY.md.
- docs/project/PENDING_DECISIONS.md.
- docs/database/DATA_MODEL.md.
- docs/database/SCHEMA.md.
- docs/database/ERD.md.
- docs/architecture/SCALABILITY.md.
- docs/api/openapi.yaml.
- docs/rf/RF004.md.

Observar especialmente:

- RN-013: maioridade.
- RN-014: requisitos cadastrais.
- RN-015: autenticação e recuperação.
- RN-016: alterações sensíveis.
- RN-018: exclusão de contas.
- RN-019: autenticação e titularidade.
- RN-026: privacidade.
- RN-027: minimização de dados.
- PD-12: infraestrutura e isolamento.
- PD-16: decisões relacionadas às contas.

Utilizar obrigatoriamente:

    .agents/skills/database-documentation/SKILL.md
    .agents/skills/api-documentation/SKILL.md

Não utilizar a skill crypto-integration apenas
porque este requisito envolve senhas e tokens.

A criptografia das memórias é um domínio distinto.

Não modificar unilateralmente documentos oficiais.

As escolhas técnicas deste RF constituem um perfil
inicial de implementação DEV, não a homologação
definitiva das decisões pendentes de produção.

## 4. Preservação das entregas anteriores

Preservar:

- Rails API Only.
- PostgreSQL.
- Puma.
- Solid Queue.
- Docker Compose.
- Escalabilidade horizontal.
- Separação entre app e workers.
- Migrações controladas.
- Isolamento dos ambientes.
- Health checks existentes.
- Infraestrutura SeaweedFS.
- Camada Storage.
- Tabelas comerciais do RF004.
- Restrições de integridade existentes.
- Contratos criptográficos herdados.
- Testes automatizados anteriores.

Não alterar dependências sem necessidade técnica.

Não exigir SeaweedFS para autenticação.

## 5. Estratégia de autenticação

Utilizar sessões persistidas no PostgreSQL
com tokens opacos aleatórios.

Não utilizar JWT como mecanismo principal.

A estratégia deverá permitir:

- Identificação segura da sessão.
- Expiração absoluta.
- Expiração por inatividade.
- Revogação imediata no servidor.
- Múltiplas sessões por usuário.
- Autenticação em múltiplas instâncias Rails.
- Separação entre clientes e administradores.

Não depender de sessões armazenadas exclusivamente
na memória de uma instância Rails.

Não depender de afinidade de sessão no balanceador.

Não introduzir Redis.

Não utilizar UUID de usuário como token de sessão.

## 6. Dependências

Utilizar os mecanismos consolidados do Rails
e bibliotecas adequadas para autenticação.

Adicionar a gem bcrypt, quando necessária
para utilização de has_secure_password.

Selecionar uma versão estável e compatível
com as versões existentes de Ruby e Rails.

Consultar a documentação oficial correspondente.

Atualizar:

- Gemfile.
- Gemfile.lock.

Registrar versões e dependências adicionadas.

Não introduzir frameworks completos de autenticação
sem necessidade comprovada.

Não implementar algoritmos próprios de hash de senha.

Não adicionar:

- Devise.
- Doorkeeper.
- Bibliotecas JWT.
- SDKs de login social.

A introdução futura dessas tecnologias dependerá
de necessidade técnica e avaliação específica.

## 7. Separação dos domínios de autenticação

Manter dois domínios independentes:

### Clientes

- Entidade users.
- Contatos user_emails.
- Credenciais de clientes.
- Sessões de clientes.
- Endpoints públicos de autenticação.

### Administradores

- Entidade admin_users.
- Credenciais administrativas.
- Sessões administrativas.
- Futura API privada.
- Segundo fator obrigatório.

Não utilizar:

- Um único model de identidade com flag admin.
- Uma tabela única de sessões polimórficas.
- Tokens compartilhados entre os domínios.
- Cookies compartilhados entre os domínios.
- Autorização baseada somente em e-mail.

Componentes técnicos comuns poderão ser reutilizados.

Entretanto, uma sessão pública nunca poderá
ser interpretada como sessão administrativa.

Uma senha administrativa válida, isoladamente,
nunca deverá permitir acesso administrativo.

## 8. Armazenamento de senhas

Adicionar às tabelas users e admin_users:

    password_digest

Utilizar uma migration incremental.

Permitir nulabilidade inicialmente porque
as entidades do RF004 podem existir em
estado cadastral incompleto.

Um registro sem password_digest não poderá
ser autenticado.

Utilizar BCrypt por meio de mecanismos
consolidados do Rails.

Garantir:

- Salt individual gerado pela biblioteca.
- Hash adaptativo.
- Custo computacional apropriado.
- Verificação segura de senha.
- Ausência de senha em texto puro no banco.

Não utilizar SHA-256 diretamente para
armazenamento de senhas.

Não utilizar criptografia reversível
como substituto de hash de senha.

Não reutilizar mecanismos criptográficos
das cápsulas para armazenamento de senhas.

Não utilizar MASTER ou Capsule Keys.

## 9. Política inicial de senhas

Adotar como proposta técnica inicial:

- Mínimo de 15 caracteres.
- Máximo de 72 bytes, considerando BCrypt.
- Permitir espaços.
- Permitir caracteres especiais.
- Permitir caracteres Unicode válidos.

Não exigir obrigatoriamente:

- Uma letra maiúscula.
- Uma letra minúscula.
- Um número.
- Um símbolo.

Priorizar comprimento e resistência
a senhas previsíveis.

Não truncar senhas silenciosamente.

Não remover espaços das senhas.

Não converter senhas para maiúsculas
ou minúsculas.

Não alterar silenciosamente a representação
dos caracteres.

Validar explicitamente o limite de bytes.

Não impor alterações periódicas automáticas
de senha neste requisito.

Não implementar redefinição de senha.

Documentar que o limite de 72 bytes decorre
do algoritmo selecionado, e não de uma
regra comercial definitiva.

Avaliar o custo BCrypt no ambiente real DEV.

Não reduzir o custo computacional de produção
para acelerar testes.

O ambiente test poderá utilizar configuração
específica de custo reduzido.

Não permitir que essa configuração seja
aplicada acidentalmente fora de test.

## 10. Elegibilidade para autenticação pública

A autenticação deverá utilizar:

- E-mail verificado.
- Senha válida.
- Conta elegível.

A elegibilidade inicial deverá exigir:

- Usuário existente.
- Senha configurada.
- Declaração de maioridade registrada.
- Entre dois e cinco e-mails verificados.
- WhatsApp verificado.

Utilizar os campos existentes no RF004.

Não considerar a existência de uma conta
no banco como autorização para login.

Não permitir autenticação mediante:

- E-mail não verificado.
- Telefone.
- Nome.
- UUID.
- Login social.

Não implementar cadastro neste RF.

Não criar um endpoint para marcar contatos
como verificados.

Não criar um mecanismo público para ativar
contas incompletas.

Documentar que os aceites jurídicos, verificação
de maioridade e demais condições definitivas
de ativação serão incorporados posteriormente.

As contas elegíveis utilizadas nesta entrega
deverão ser exclusivamente sintéticas.

O perfil de autenticação DEV não representa
uma conta homologada para operação comercial.

## 11. Normalização de e-mail

Reutilizar a política de normalização
implementada no RF004.

Garantir que:

- O login seja insensível à caixa conforme
  a política existente.
- Pontos sejam preservados.
- Sufixos com sinal de mais sejam preservados.
- A busca utilize a forma canônica.
- A identificação utilize o índice existente.

Não implementar uma segunda política
de normalização incompatível.

A autenticação poderá ocorrer com qualquer
e-mail verificado pertencente à conta,
desde que todos os requisitos sejam satisfeitos.

Não exigir um e-mail principal.

## 12. Proteção contra enumeração de contas

As falhas de autenticação deverão utilizar
resposta genérica.

Não revelar ao cliente:

- Se o e-mail existe.
- Se o e-mail está verificado.
- Se a senha está incorreta.
- Se o usuário possui senha configurada.
- Se a conta está incompleta.
- Quantos contatos estão verificados.

Resposta de referência:

    HTTP 401 Unauthorized

    {
      "error": {
        "code": "invalid_credentials",
        "message": "Credenciais inválidas."
      }
    }

Utilizar mecanismo seguro de comparação.

Reduzir diferenças observáveis de tempo
entre contas existentes e inexistentes.

Quando apropriado, realizar uma operação
BCrypt equivalente para identidades
inexistentes ou inelegíveis.

Não executar BCrypt antes dos controles
de abuso que possam rejeitar a solicitação
com segurança.

Não alegar proteção absoluta contra
ataques de temporização.

## 13. Tokens de sessão

Gerar tokens utilizando CSPRNG.

Utilizar a biblioteca padrão SecureRandom
ou mecanismo consolidado equivalente.

Cada token deverá possuir pelo menos
256 bits de entropia.

Utilizar representação adequada para
transporte em cookies.

O token deverá ser:

- Aleatório.
- Imprevisível.
- Único.
- Independente do UUID do usuário.
- Independente da senha.
- Independente de outros tokens.

Não incluir dados pessoais no token.

Não utilizar tokens sequenciais.

Não utilizar timestamps como fonte
principal de aleatoriedade.

Não utilizar dados cadastrais como
parte do segredo.

## 14. Persistência dos tokens

Armazenar exclusivamente o digest SHA-256
dos tokens de sessão.

Não armazenar o token original no PostgreSQL.

O valor original deverá existir somente
durante sua geração, transporte autorizado
e utilização pelo cliente.

Utilizar representação canônica para
o digest persistido.

Implementar índice único.

Garantir que o digest não seja aceito
diretamente como credencial de autenticação.

Não registrar tokens ou digests em logs.

Não incluir tokens em URLs.

Não retornar tokens em respostas JSON
de autenticação no perfil navegador.

Documentar a diferença entre:

- BCrypt para senhas de usuários.
- SHA-256 para tokens aleatórios de alta entropia.
- SHA-256 para integridade dos objetos.
- AES-GCM para criptografia de memórias.

Esses mecanismos possuem responsabilidades distintas.

## 15. Tabela user_sessions

Criar tabela exclusiva para sessões públicas.

Estrutura inicial proposta:

| Campo | Tipo | Obrigatório |
| --- | --- | --- |
| id | UUID | Sim |
| user_id | UUID | Sim |
| token_digest | String | Sim |
| csrf_token_digest | String | Sim |
| authenticated_at | Datetime | Sim |
| last_seen_at | Datetime | Sim |
| expires_at | Datetime | Sim |
| revoked_at | Datetime | Não |
| created_at | Datetime | Sim |
| updated_at | Datetime | Sim |

Implementar:

- PK UUID v4.
- FK obrigatória para users.
- Índice único em token_digest.
- Índices necessários para consultas
  e limpeza de sessões.
- Constraints de formato.
- Constraints temporais apropriadas.
- Restrição de exclusão referencial.

Não armazenar:

- Senha.
- Token original.
- Conteúdo de cookies.
- Localização geográfica.
- Fingerprint detalhado do dispositivo.
- Informações pessoais desnecessárias.

Não utilizar exclusão de usuário em cascata.

A identificação futura de dispositivos
dependerá de requisitos específicos.

## 16. Tabela admin_sessions

Criar estrutura independente para sessões
administrativas futuras.

Estrutura inicial proposta:

| Campo | Tipo | Obrigatório |
| --- | --- | --- |
| id | UUID | Sim |
| admin_user_id | UUID | Sim |
| token_digest | String | Sim |
| csrf_token_digest | String | Sim |
| authenticated_at | Datetime | Sim |
| last_seen_at | Datetime | Sim |
| expires_at | Datetime | Sim |
| mfa_verified_at | Datetime | Sim |
| revoked_at | Datetime | Não |
| created_at | Datetime | Sim |
| updated_at | Datetime | Sim |

A presença obrigatória de mfa_verified_at
representa uma condição estrutural futura
para sessões administrativas completas.

A existência desse campo não comprova
a realização segura do segundo fator.

Não implementar mecanismos que preencham
esse campo sem verificação real de MFA.

Neste RF:

- Não criar sessões administrativas operacionais.
- Não disponibilizar emissão de tokens administrativos.
- Não implementar login administrativo.
- Não criar bypass de MFA.
- Não criar administrador padrão.
- Não disponibilizar rotas administrativas.

Preparar somente a estrutura persistente
e as fronteiras do domínio.

Testes de constraints poderão utilizar
registros sintéticos sem torná-los utilizáveis
como credenciais administrativas.

A emissão de sessões administrativas ficará
bloqueada até os requisitos específicos.

## 17. Expiração de sessões

Adotar como valores iniciais de referência DEV:

### Clientes

- Validade absoluta: 24 horas.
- Limite de inatividade: 60 minutos.

### Administradores — referência futura

- Validade absoluta: 8 horas.
- Limite de inatividade: 15 minutos.

Os parâmetros administrativos deverão
ser ratificados antes de sua utilização.

Externalizar os valores operacionais públicos.

Validar configurações na inicialização
ou antes da utilização da autenticação.

Não permitir valores:

- Negativos.
- Inválidos.
- Ilimitados.
- Incompatíveis entre si.

A validade absoluta não deverá ser prorrogada
automaticamente a cada requisição.

O limite de inatividade deverá ser calculado
a partir de atividade autenticada válida.

Utilizar UTC.

Não confiar no relógio fornecido pelo navegador.

Uma sessão expirada deverá ser rejeitada
mesmo que permaneça armazenada no banco.

Não depender de jobs de limpeza para
garantir a expiração.

Não implementar remember me neste requisito.

## 18. Atualização da atividade da sessão

Atualizar last_seen_at após uma requisição
autenticada válida, conforme política documentada.

Evitar uma escrita PostgreSQL desnecessária
para cada requisição.

Utilizar intervalo de atualização de
referência de até 60 segundos.

Garantir que atualizações concorrentes:

- Não retrocedam last_seen_at.
- Não reativem sessões revogadas.
- Não prorroguem a validade absoluta.
- Não reativem sessões expiradas.

Documentar a granularidade introduzida
pelo mecanismo de atualização.

Não armazenar atividade exclusivamente
na memória de uma instância.

Não introduzir Redis.

## 19. Revogação de sessões

Implementar revogação persistente.

Uma sessão revogada deverá ser rejeitada
em qualquer instância da aplicação.

Implementar operações internas para:

- Revogar uma sessão específica.
- Revogar todas as sessões de determinado usuário.

A revogação deverá ser idempotente.

Utilizar revoked_at como registro temporal.

Não permitir que uma atualização concorrente
de last_seen_at remova a revogação.

Não depender da exclusão física da sessão.

Documentar que requisições já autorizadas
e em execução podem exigir controles
transacionais adicionais em operações sensíveis.

Não implementar endpoints de gerenciamento
de dispositivos neste RF.

A revogação de todas as sessões será
uma capacidade interna preparada para
futuros fluxos de segurança.

## 20. Cookies de autenticação

Utilizar cookies para transporte
do token opaco no navegador.

O cookie público deverá possuir:

- HttpOnly.
- SameSite=Lax como perfil inicial.
- Path apropriado.
- Ausência de Domain compartilhado.
- Expiração compatível com a sessão.

Em ambientes HTTPS:

- Secure obrigatório.
- Preferir prefixo __Host- quando compatível.
- Path=/ quando utilizado o prefixo __Host-.
- Não definir atributo Domain.

Permitir cookie sem Secure exclusivamente
em desenvolvimento HTTP local autorizado.

Não permitir essa exceção em produção.

Utilizar nomes diferentes para cookies
públicos e administrativos futuros.

Não compartilhar cookies entre os domínios.

Não utilizar localStorage ou sessionStorage
para armazenamento do token de sessão.

Não retornar o token de sessão no corpo JSON.

Não implementar autenticação alternativa
por Bearer Token neste requisito.

O suporte a aplicativos móveis futuros
deverá ser tratado por contrato específico.

## 21. Proteção contra session fixation

Após autenticação bem-sucedida:

- Gerar novo token de sessão.
- Gerar novo token CSRF.
- Criar uma nova sessão persistente.
- Não reutilizar tokens fornecidos pelo cliente.

Quando houver sessão pública anterior
associada ao mesmo navegador:

- Revogar a sessão anterior apresentada,
  quando válida.
- Substituir o cookie.
- Invalidar o contexto CSRF anterior.

Não revogar automaticamente todas as outras
sessões do usuário durante um login normal.

Não permitir que o navegador selecione
o identificador da nova sessão.

## 22. Proteção CSRF

Como a autenticação utiliza cookies,
implementar proteção explícita contra CSRF.

Não assumir que Rails API Only fornece
automaticamente todos os controles necessários.

Não depender exclusivamente de SameSite.

A proteção deverá contemplar:

- Login CSRF.
- Logout CSRF.
- Requisições autenticadas que alteram estado.
- Validação de Origin.
- Token CSRF vinculado à sessão.
- Comparação segura.
- Rejeição de origens não autorizadas.

Para o login, que ocorre antes da sessão:

- Exigir Origin autorizado.
- Rejeitar origens ausentes ou nulas
  no perfil navegador deste RF.
- Exigir Content-Type application/json.
- Exigir cabeçalho não simples específico
  do contrato de autenticação.
- Validar o comportamento do preflight CORS.

Cabeçalho de referência:

    X-Capsule-Client: web

O cabeçalho não representa uma credencial
de autenticação.

Para operações autenticadas que alteram estado:

    X-CSRF-Token

O token CSRF deverá:

- Ser aleatório.
- Estar vinculado à sessão corrente.
- Ser diferente do token de autenticação.
- Não aparecer em URLs.
- Não aparecer em logs.
- Ser invalidado com a sessão.

Utilizar digest persistido para validação.

Definir como o frontend recuperará o token
CSRF após recarregar a página, sem expor
o segredo de autenticação.

Uma abordagem aceitável consiste em utilizar
cookie CSRF separado, legível pelo frontend
quando compatível com a topologia autorizada,
cujo valor seja validado contra a sessão.

Caso a topologia exija entrega do token
por resposta JSON, documentar mecanismo
seguro de recuperação que não provoque
rotação concorrente entre abas.

Não criar um endpoint GET que altere
estado de segurança sem justificativa.

Não implementar exceções genéricas
de CSRF para facilitar testes.

## 23. CORS

Configurar política explícita de CORS.

Permitir somente origens confiáveis
externalizadas por ambiente.

Não utilizar:

    Access-Control-Allow-Origin: *

em conjunto com autenticação por cookies.

Não refletir arbitrariamente o Origin recebido.

Não aceitar indiscriminadamente subdomínios.

Não utilizar comparação parcial de strings
para validar origens.

Validar esquema, hostname e porta.

Permitir credenciais somente para
origens expressamente autorizadas.

Permitir somente:

- Métodos necessários.
- Cabeçalhos necessários.
- Origens necessárias.

As configurações DEV poderão utilizar
origens localhost previamente definidas.

Não considerar localhost e 127.0.0.1
automaticamente equivalentes.

Documentar a necessidade de compatibilidade
entre frontend e API no desenvolvimento.

Preferir implantação futura same-site
quando possível.

Não enfraquecer cookies para antecipar
uma topologia cross-site ainda não definida.

Caso seja necessária uma dependência
adicional para CORS, justificar e registrar.

Preservar PD-12.

## 24. Controle de tentativas abusivas

Implementar rate limiting persistente
e compartilhado pelo PostgreSQL.

O controle deverá funcionar com múltiplas
instâncias da API.

Aplicar limites complementares por:

- Endereço IP confiável.
- Identidade de login normalizada.

Não utilizar somente um limite global.

Não depender exclusivamente de memória
local ou Rails cache em memória.

Não introduzir Redis.

Não persistir senhas.

Não persistir o endereço de e-mail
em texto puro na tabela de rate limiting.

Utilizar identificadores derivados por
HMAC-SHA256 com segredo específico do domínio.

Separar identificadores por finalidade:

- Cliente por identidade.
- Cliente por IP.
- Domínio administrativo futuro.

Não reutilizar Capsule Keys ou MASTER.

O segredo de HMAC deverá ser externalizado.

Não incluir segredo real no .env.example.

Documentar o impacto da rotação desse segredo
sobre os contadores ativos.

## 25. Tabela authentication_rate_limits

Estrutura inicial proposta:

| Campo | Tipo | Obrigatório |
| --- | --- | --- |
| id | UUID | Sim |
| scope | String | Sim |
| subject_digest | String | Sim |
| window_started_at | Datetime | Sim |
| attempts_count | Integer | Sim |
| created_at | Datetime | Sim |
| updated_at | Datetime | Sim |

A estrutura poderá ser ajustada conforme
o algoritmo de limitação selecionado.

Implementar:

- Índice único adequado à estratégia.
- Constraints de valores não negativos.
- Atualização atômica.
- Identificação de registros expirados.
- Índices necessários para limpeza.

Não criar registros ilimitados para
toda requisição HTTP da aplicação.

Aplicar os controles somente aos fluxos
pertinentes de autenticação.

Evitar crescimento indefinido da tabela.

Não utilizar registros de rate limiting
como trilha de auditoria permanente.

## 26. Política inicial de rate limiting

Valores de referência DEV:

- Por identidade: 5 tentativas em 15 minutos.
- Por IP: 30 tentativas em 15 minutos.

Externalizar e validar os valores.

Utilizar algoritmo documentado com
atualização atômica no PostgreSQL.

Contabilizar ou reservar tentativas
antes da operação BCrypt, evitando
que requisições concorrentes ultrapassem
o limite sem controle.

Documentar:

- Algoritmo adotado.
- Limitações das janelas fixas, se utilizadas.
- Comportamento após autenticação válida.
- Expiração das janelas.
- Condições de bloqueio temporário.
- Comportamento com solicitações concorrentes.

Não implementar bloqueio permanente
automático de conta.

Não exigir intervenção administrativa
para desbloqueio rotineiro.

Não utilizar rate limiting como único
mecanismo de defesa contra ataques.

Documentar risco de bloqueio temporário
induzido por terceiros.

Quando o limite for atingido:

    HTTP 429 Too Many Requests

Utilizar Retry-After quando calculável.

Não revelar detalhes da conta protegida.

A resposta deverá possuir formato genérico.

## 27. Identificação confiável de IP

Utilizar os mecanismos seguros do Rails
para obtenção do endereço IP do cliente.

Não confiar diretamente em:

- X-Forwarded-For.
- X-Real-IP.
- CF-Connecting-IP.
- Outros cabeçalhos controláveis pelo cliente.

Configurar proxies confiáveis explicitamente
quando a infraestrutura exigir.

No ambiente DEV sem proxy autorizado,
utilizar o endereço obtido da conexão
conforme o contrato do Rails.

Testar tentativas de falsificação
de cabeçalhos de encaminhamento.

Não configurar todas as redes como
proxies confiáveis.

A configuração definitiva de Nginx,
Cloudflare e demais proxies pertence
à infraestrutura futura.

## 28. Endpoints públicos

Implementar exclusivamente:

    POST   /api/v1/auth/login
    GET    /api/v1/auth/me
    DELETE /api/v1/auth/logout

Não criar endpoints administrativos.

Não criar endpoints de cadastro,
recuperação ou verificação de contatos.

Os endpoints deverão utilizar:

- JSON.
- Versionamento existente.
- Respostas HTTP apropriadas.
- Contrato OpenAPI.
- Tratamento consistente de erros.

## 29. Endpoint de login

    POST /api/v1/auth/login

Corpo de referência:

    {
      "email": "cliente@example.com",
      "password": "senha-sintetica"
    }

Fluxo:

1. Validar origem e contrato CSRF pré-login.
2. Validar tamanho e estrutura da requisição.
3. Normalizar o e-mail.
4. Aplicar controles de tentativas.
5. Localizar contato de e-mail.
6. Verificar credenciais.
7. Verificar elegibilidade cadastral.
8. Gerar nova sessão.
9. Gerar contexto CSRF.
10. Persistir a sessão.
11. Emitir cookie de autenticação.
12. Retornar resposta mínima.

Em caso de sucesso:

    HTTP 200 OK

Resposta de referência:

    {
      "user": {
        "id": "uuid-do-usuario",
        "name": "Cliente de Teste"
      }
    }

A entrega do contexto CSRF deverá seguir
o mecanismo documentado neste RF.

Não retornar:

- Password digest.
- Session token.
- Token digest.
- Outros e-mails.
- WhatsApp.
- Dados administrativos.
- Metadados de segurança internos.

A resposta não deverá ser armazenada
em cache compartilhado.

## 30. Endpoint de identificação

    GET /api/v1/auth/me

Responsabilidade:

- Identificar o usuário autenticado.
- Validar a sessão apresentada.
- Validar expiração.
- Validar revogação.
- Validar a elegibilidade aplicável.

Resposta de referência:

    HTTP 200 OK

    {
      "user": {
        "id": "uuid-do-usuario",
        "name": "Cliente de Teste"
      }
    }

Na ausência de sessão válida:

    HTTP 401 Unauthorized

Não aceitar user_id fornecido pelo
cliente como identidade autenticada.

Não permitir consulta de outros usuários.

Não retornar conteúdo comercial.

Não retornar dados administrativos.

Não alterar informações cadastrais.

## 31. Endpoint de logout

    DELETE /api/v1/auth/logout

Responsabilidades:

- Validar origem.
- Validar contexto CSRF quando houver
  sessão autenticada válida.
- Revogar a sessão corrente.
- Remover o cookie de autenticação.
- Remover o contexto CSRF correspondente.

Resposta:

    HTTP 204 No Content

O logout deverá ser idempotente.

Quando a sessão já estiver ausente,
expirada ou revogada, permitir limpeza
do cookie após validação da origem
e dos controles aplicáveis.

Não utilizar GET para logout.

Não revogar todas as sessões do usuário.

Não alterar a senha.

Não excluir a conta.

A remoção do cookie deverá utilizar
atributos de escopo compatíveis com
os utilizados em sua criação.

## 32. Identidade autenticada na aplicação

Implementar mecanismo centralizado
para resolução da identidade corrente.

Poderá utilizar ActiveSupport::CurrentAttributes
ou mecanismo equivalente apropriado.

Responsabilidades:

- Resolver o usuário autenticado.
- Resolver a sessão corrente.
- Disponibilizar identidade durante a requisição.
- Limpar o contexto ao finalizar a requisição.
- Não compartilhar identidade entre threads.

Não persistir contexto autenticado
em variáveis globais.

Não propagar automaticamente a identidade
do navegador para jobs assíncronos.

Jobs futuros deverão receber identificadores
explícitos e aplicar seus próprios controles.

Não implementar um current_user que
possa representar simultaneamente
clientes e administradores.

## 33. Controllers

Organizar os controllers respeitando
as convenções Rails existentes.

Estrutura de referência:

    app/controllers/api/v1/auth/
        sessions_controller.rb
        me_controller.rb

Criar componentes reutilizáveis para:

- Autenticação obrigatória.
- Resolução da sessão.
- Tratamento de erros.
- Proteção CSRF.
- Validação de origem.

Não utilizar mecanismos genéricos
que permitam contornar autenticação
por configuração insegura.

Rotas públicas de health check deverão
permanecer independentes da autenticação.

Não adicionar autenticação obrigatória
global que interrompa liveness e readiness.

## 34. Serviços de autenticação

Estrutura de referência:

    app/services/authentication/
        password_policy.rb
        session_token.rb
        csrf_protection.rb
        rate_limiter.rb
        configuration.rb
        errors.rb
        users/
            eligibility.rb
            authenticate.rb
            session_manager.rb

Adaptar a estrutura às convenções reais.

Não criar uma classe para cada operação
quando uma estrutura menor for suficiente.

Manter as responsabilidades separadas:

- Política de senha.
- Verificação de credenciais.
- Elegibilidade cadastral.
- Emissão de sessões.
- Validação de sessões.
- Revogação.
- Controle de abuso.
- Proteção CSRF.

Não implementar fluxo administrativo
de autenticação completa.

Não criar métodos administrativos
que possam emitir sessão sem MFA.

## 35. Variáveis de ambiente

Externalizar as configurações necessárias.

Nomenclatura de referência:

    AUTH_USER_SESSION_TTL_SECONDS
    AUTH_USER_IDLE_TIMEOUT_SECONDS
    AUTH_SESSION_TOUCH_INTERVAL_SECONDS

    AUTH_LOGIN_IDENTITY_MAX_ATTEMPTS
    AUTH_LOGIN_IDENTITY_WINDOW_SECONDS

    AUTH_LOGIN_IP_MAX_ATTEMPTS
    AUTH_LOGIN_IP_WINDOW_SECONDS

    AUTH_RATE_LIMIT_HMAC_SECRET
    AUTH_ALLOWED_ORIGINS
    AUTH_COOKIE_SECURE

    AUTH_BCRYPT_COST

Os nomes poderão ser adaptados.

Não permitir configuração insegura
fora dos ambientes expressamente autorizados.

A configuração test deverá ser independente.

Não utilizar segredos reais em exemplos.

Atualizar .env.example.

Garantir que o mecanismo de inicialização
do RF001 permaneça funcional.

A ausência de configuração obrigatória
de autenticação deverá falhar de forma fechada,
sem permitir login desprotegido.

Não desabilitar rate limiting por falta
de segredo de HMAC.

Não desabilitar CSRF por configuração ausente.

## 36. Limites de entrada

Aplicar limites técnicos apropriados
às requisições de autenticação.

Validar:

- Content-Type.
- Estrutura JSON.
- Tipo dos parâmetros.
- Comprimento do e-mail.
- Comprimento da senha.
- Tamanho máximo da requisição.
- Campos inesperados, conforme contrato.

Não permitir que entradas excessivamente
grandes provoquem trabalho BCrypt
ou armazenamento desnecessário.

Tratar JSON inválido de maneira controlada.

Não retornar stack traces.

Não refletir a senha em mensagens
de validação.

Não aceitar objetos ou arrays como senha.

## 37. Contrato de erros HTTP

Padronizar os erros dos novos endpoints.

Categorias iniciais:

- 400 Bad Request.
- 401 Unauthorized.
- 403 Forbidden.
- 413 Content Too Large.
- 415 Unsupported Media Type.
- 429 Too Many Requests.
- 503 Service Unavailable.

Utilizar cada status conforme sua finalidade.

Exemplo:

    {
      "error": {
        "code": "authentication_required",
        "message": "Autenticação necessária."
      }
    }

Os códigos deverão ser estáveis.

Não utilizar detalhes internos de exceções
como mensagens públicas.

Falhas do PostgreSQL não deverão ser
interpretadas como autenticação válida.

Falhas do rate limiting não deverão
permitir acesso sem proteção.

Não converter indisponibilidade
automaticamente em credenciais inválidas.

Preservar a privacidade das contas.

## 38. Cache de respostas

As respostas de autenticação deverão
utilizar controles adequados de cache.

Adotar:

    Cache-Control: no-store

para respostas que contenham:

- Identidade autenticada.
- Contexto CSRF.
- Resultados sensíveis de autenticação.

Não permitir armazenamento em CDN
ou cache HTTP compartilhado.

Não implementar integração com CDN.

Documentar os requisitos futuros
de proxy reverso.

## 39. Logging e informações sensíveis

Revisar os filtros existentes.

Proteger:

- password.
- password_confirmation.
- password_digest.
- token.
- token_digest.
- session_token.
- csrf_token.
- csrf_token_digest.
- Cookies.
- Authorization.
- Segredos de configuração.
- E-mails e telefones quando aplicável.

Não registrar:

- Corpo integral de login.
- Cabeçalho Cookie.
- Cabeçalho Set-Cookie.
- Senhas.
- Tokens.
- Credenciais administrativas.

Registrar somente eventos técnicos
necessários ao diagnóstico:

- Instante UTC.
- Domínio de autenticação.
- Resultado genérico.
- Request ID.
- Categoria técnica de falha.
- Duração quando pertinente.

Não criar uma tabela de auditoria
comercial definitiva neste RF.

Documentar que logs técnicos não
substituem futura auditoria de segurança.

## 40. Limpeza de sessões e rate limiting

Utilizar Solid Queue quando necessário
para manutenção periódica.

Implementar mecanismo limitado para
remover registros técnicos expirados
após um período configurável.

Valores iniciais de referência DEV:

- Sessões expiradas ou revogadas:
  retenção técnica de sete dias.
- Contadores de rate limiting expirados:
  retenção técnica de 24 horas após o fim
  da respectiva janela.

Esses valores não representam política
definitiva de retenção de produção.

A limpeza deverá:

- Ser executada em lotes limitados.
- Ser idempotente.
- Ser segura em concorrência.
- Preservar sessões válidas.
- Preservar contadores ainda ativos.
- Evitar transações excessivamente longas.

Não excluir:

- Usuários.
- Administradores.
- Contatos.
- Cápsulas.
- Objetos armazenados.
- Registros comerciais.

Não confundir limpeza de sessões
com exclusão de contas.

Não depender da limpeza para expiração
ou revogação efetiva.

Utilizar o agendamento já suportado
pela infraestrutura Solid Queue.

Não adicionar um novo scheduler externo.

## 41. Isolamento administrativo

Garantir neste requisito:

- Ausência de rotas administrativas públicas.
- Ausência de login administrativo.
- Ausência de emissão de sessão administrativa.
- Separação das tabelas de identidade.
- Separação das tabelas de sessões.
- Separação conceitual dos cookies.
- Ausência de bypass de MFA.

Não considerar a separação de tabelas
como isolamento completo de infraestrutura.

Não alegar que o processo público já possui
credenciais PostgreSQL segregadas para
acesso administrativo se isso ainda não
foi implementado.

Documentar essa limitação explicitamente.

O requisito futuro de isolamento administrativo
deverá contemplar:

- Processo privado da API.
- Rotas privadas.
- Rede privada.
- Credenciais independentes.
- Autenticação administrativa.
- MFA obrigatório.
- Autorização.
- VPN.
- Firewall.

Não provisionar essas infraestruturas
neste requisito.

## 42. Migrations

Criar migrations incrementais para:

- password_digest em users.
- password_digest em admin_users.
- user_sessions.
- admin_sessions.
- authentication_rate_limits.

Utilizar UUID v4 nas novas tabelas.

Preservar os registros existentes.

Não criar senhas automaticamente.

Não preencher password_digest
com valores padrões.

Não ativar contas existentes.

Não remover constraints anteriores.

Não modificar migrations históricas.

Atualizar db/schema.rb.

Validar:

1. Banco novo.
2. Migração incremental desde RF004.
3. Preservação dos registros anteriores.
4. Preservação das tabelas Solid Queue.
5. Rollback descartável.
6. Reaplicação das migrations.

Não executar rollback destrutivo
em ambientes compartilhados.

Documentar que a reversão das migrations
pode eliminar sessões e credenciais
configuradas após a migração.

## 43. Testes de senhas

Implementar testes RSpec para:

- Configuração segura de password_digest.
- Hash BCrypt válido.
- Senha correta.
- Senha incorreta.
- Conta sem senha.
- Senha abaixo do mínimo.
- Senha acima do limite de bytes.
- Senhas com espaços.
- Senhas Unicode.
- Ausência de truncamento silencioso.
- Ausência de senha em texto puro.
- Salts diferentes para senhas iguais.
- Isolamento da configuração de custo test.

Testar os caminhos reais de atribuição
de senha utilizados pela implementação.

Não depender somente de validação
em controllers para proteger senhas.

## 44. Testes de elegibilidade

Validar:

- Usuário com cadastro estrutural incompleto.
- Usuário sem declaração de maioridade.
- Usuário sem senha.
- Usuário sem e-mail verificado.
- Usuário com somente um e-mail verificado.
- Usuário com dois e-mails verificados.
- Usuário com cinco e-mails verificados.
- Usuário com mais de cinco e-mails verificados.
- Usuário sem WhatsApp.
- Usuário com WhatsApp não verificado.
- Usuário elegível com contatos verificados.
- Login utilizando e-mail alternativo verificado.
- Rejeição de e-mail alternativo não verificado.

Utilizar dados sintéticos.

Não adicionar endpoints de verificação
para preparar os testes.

## 45. Testes de sessões

Validar:

- Geração de tokens aleatórios.
- Persistência somente do digest.
- Unicidade.
- Autenticação com token válido.
- Rejeição de token inválido.
- Rejeição do digest utilizado como token.
- Rejeição de sessão expirada.
- Expiração por inatividade.
- Revogação.
- Logout.
- Revogação repetida.
- Revogação de todas as sessões.
- Múltiplas sessões por usuário.
- Renovação de token após novo login.
- Invalidação do contexto CSRF anterior.
- Proteção contra session fixation.
- Atualizações concorrentes de last_seen_at.
- Impossibilidade de reativar sessão revogada.
- Impossibilidade de prolongar validade absoluta.

Utilizar controle explícito do relógio
nos testes temporais.

Não depender de esperas reais prolongadas.

## 46. Testes dos endpoints

Implementar request specs para:

### Login

- Login válido.
- Senha inválida.
- E-mail inexistente.
- E-mail não verificado.
- Conta incompleta.
- Normalização de e-mail.
- JSON inválido.
- Content-Type incorreto.
- Entrada excessivamente grande.
- Rate limiting.
- Origem inválida.
- Ausência do controle CSRF pré-login.

### Identificação

- Sessão válida.
- Sessão ausente.
- Sessão inválida.
- Sessão revogada.
- Sessão expirada.
- Tentativa de utilizar UUID de outro usuário.
- Resposta contendo somente campos permitidos.

### Logout

- Sessão válida.
- CSRF válido.
- CSRF ausente.
- CSRF inválido.
- Origem inválida.
- Revogação persistida.
- Remoção do cookie.
- Repetição de logout.
- Preservação das demais sessões do usuário.

Validar status HTTP e estrutura JSON.

Não verificar somente status HTTP.

## 47. Testes de segurança

Validar obrigatoriamente:

- Cookies HttpOnly.
- Cookies Secure fora do HTTP local autorizado.
- Configuração SameSite.
- Ausência de Domain compartilhado.
- Ausência de token de sessão no JSON.
- Ausência de tokens nas URLs.
- Ausência de tokens e senhas nos logs.
- Rejeição de CSRF inválido.
- Rejeição de CSRF de outra sessão.
- Rejeição de origens não autorizadas.
- Rejeição de Origin null.
- Rejeição de origem ausente quando exigida.
- Preflight CORS permitido e rejeitado.
- Ausência de CORS wildcard com credenciais.
- Proteção contra falsificação de IP por headers.
- Ausência de rotas administrativas.
- Impossibilidade de login administrativo.
- Impossibilidade de emissão administrativa
  sem MFA implementado.
- Rejeição de parâmetros inesperados sensíveis.
- Proteção contra enumeração por conteúdo
  e status das respostas de falha.

Utilizar exclusivamente dados sintéticos.

Não realizar testes contra sistemas
ou contas reais.

## 48. Testes de rate limiting

Validar:

- Contador inicial.
- Incremento atômico.
- Limite por identidade.
- Limite por IP.
- Expiração da janela.
- Retry-After.
- Separação de escopos.
- Normalização antes da identificação.
- Ausência de e-mail em texto puro.
- Ausência de IP bruto na tabela de limites.
- Concorrência entre conexões PostgreSQL.
- Limpeza de registros expirados.
- Preservação de registros ativos.
- Falha fechada quando o controle
  não puder ser executado.

Testar solicitações simultâneas.

Não utilizar somente simulações de memória
para comprovar integridade concorrente.

## 49. Validação de escalabilidade

Executar:

- Duas instâncias da API.
- Dois workers.
- Um PostgreSQL compartilhado.

Não exigir SeaweedFS.

Validar o seguinte cenário:

1. Autenticar pela primeira instância.
2. Obter o cookie de sessão.
3. Consultar /auth/me pela segunda instância.
4. Confirmar identidade autenticada.
5. Executar logout pela segunda instância.
6. Reutilizar o token antigo na primeira.
7. Confirmar rejeição da sessão.

Utilizar o mesmo contexto autorizado
de origem e cookie nos ensaios.

Validar rate limiting compartilhado:

1. Realizar tentativas em ambas as APIs.
2. Confirmar contagem compartilhada.
3. Atingir o limite distribuído.
4. Confirmar rejeição em ambas as instâncias.
5. Validar expiração do limite.

Demonstrar que nenhuma garantia depende
de memória local de um processo.

Não realizar teste de carga.

## 50. Health checks e regressão

Preservar:

    GET /api/v1/health/live
    GET /api/v1/health/ready

Não exigir sessão nesses endpoints.

Não adicionar autenticação global
que interrompa as verificações.

Não adicionar SeaweedFS como dependência
de autenticação.

Validar a disponibilidade dos endpoints
existentes conforme o RF001.

Preservar a suíte padrão dos RFs anteriores.

Não executar integralmente a suíte real
de storage ou os verificadores criptográficos
quando não houver alterações pertinentes.

Registrar explicitamente os testes
executados e não executados.

## 51. Documentação do banco de dados

Utilizar a skill database-documentation.

Atualizar:

    docs/database/SCHEMA.md
    docs/database/DATA_MODEL.md
    docs/database/ERD.md
    docs/database/README.md

Documentar:

- Novos campos.
- Novas tabelas.
- Tipos.
- Nulabilidade.
- Índices.
- Foreign keys.
- Constraints.
- Relacionamentos.
- Expiração.
- Revogação.
- Limpeza.
- Separação entre domínios.
- Limitações.

Distinguir a estrutura administrativa
preparada da autenticação administrativa
efetivamente disponível.

Não documentar funcionalidades futuras
como implementadas.

## 52. Documentação da API

Utilizar a skill api-documentation.

Atualizar:

    docs/api/openapi.yaml

Documentar:

- POST /api/v1/auth/login.
- GET /api/v1/auth/me.
- DELETE /api/v1/auth/logout.
- Autenticação por cookie.
- Contrato de CSRF.
- Cabeçalhos exigidos.
- Request bodies.
- Respostas.
- Status HTTP.
- Rate limiting.
- Retry-After.
- Exemplos sintéticos.

Não documentar rotas administrativas
que ainda não existem.

Não incluir credenciais reais.

Validar o contrato OpenAPI.

Garantir correspondência com as rotas
efetivamente implementadas.

## 53. Documentação de segurança

Criar:

    docs/security/AUTHENTICATION.md

Documentar:

- Arquitetura de autenticação.
- Separação entre clientes e administradores.
- Política de senhas.
- BCrypt.
- Tokens opacos.
- Persistência de digests.
- Cookies.
- CSRF.
- CORS.
- Rate limiting.
- Expiração.
- Revogação.
- Session fixation.
- Isolamento entre processos.
- Proteção contra enumeração.
- Limitações.
- Requisitos futuros de MFA.
- Requisitos futuros de isolamento administrativo.

Identificar os valores operacionais
iniciais como perfil DEV.

Não apresentar a entrega como
homologação completa de segurança.

## 54. Documentação operacional

Criar:

    docs/operations/AUTHENTICATION_DEV.md

Documentar:

- Configuração do ambiente.
- Geração do segredo de rate limiting.
- Variáveis necessárias.
- Preparação de dados sintéticos.
- Execução dos testes.
- Login DEV.
- Consulta da identidade.
- Logout.
- Diagnóstico de CSRF.
- Diagnóstico de CORS.
- Diagnóstico de cookies.
- Diagnóstico de rate limiting.
- Limpeza de registros técnicos.
- Verificação entre réplicas.

Não disponibilizar um comando de produção
para criação de usuário privilegiado.

Não incluir senhas ou segredos reais.

Não utilizar credenciais padrão
permanentes para desenvolvimento.

## 55. ADR

Criar o próximo ADR disponível.

Título de referência:

    ADR-005 — Fundação de autenticação e segurança

Registrar:

- Sessões persistidas no PostgreSQL.
- Alternativas avaliadas.
- Motivo para não utilizar JWT inicialmente.
- Estratégia BCrypt.
- Tokens opacos.
- Digest SHA-256.
- Cookies HttpOnly.
- Proteção CSRF.
- Política CORS.
- Rate limiting compartilhado.
- Expiração e revogação.
- Separação dos domínios.
- Compatibilidade com escalabilidade horizontal.
- Limitações do perfil DEV.
- Decisões ainda dependentes de aprovação.

Não marcar PD-16 integralmente como resolvida.

## 56. Documentação geral

Atualizar:

- README.md.
- CHANGELOG.md.

Revisar:

- AGENTS.md.
- docs/architecture/SCALABILITY.md.

Atualizar somente quando houver
novas diretrizes permanentes.

Não duplicar documentação desnecessariamente.

Preservar documentos oficiais do projeto.

Registrar a versão de referência 0.5.0
conforme a estratégia existente.

## 57. Integração contínua

Preservar o workflow principal.

Incluir os novos testes de autenticação
na suíte padrão.

Não exigir SeaweedFS.

Executar:

- RSpec.
- RuboCop.
- Brakeman.
- Bundler Audit.
- Validação do OpenAPI.

Preservar isolamento do PostgreSQL de teste.

Utilizar segredos sintéticos exclusivos
da infraestrutura de testes.

Não utilizar segredos reais do GitHub
ou do ambiente de produção.

Não realizar deploy.

Registrar a diferença entre validações
locais e execução hospedada.

## 58. Qualidade e validação

Executar obrigatoriamente:

- Suíte padrão RSpec.
- Testes de autenticação.
- Testes de sessões.
- Testes de CSRF.
- Testes de CORS.
- Testes de rate limiting.
- Testes de concorrência.
- Testes de constraints.
- Testes de migrations.
- Validação entre duas réplicas.
- RuboCop.
- Brakeman.
- Bundler Audit.
- Validação Compose.
- Validação OpenAPI.

Não reduzir mecanismos de segurança
apenas para obter aprovação de testes.

Não omitir testes que falharam.

Registrar correções realizadas
durante a implementação.

Não alegar conformidade integral
com padrões de segurança externos
sem avaliação específica.

## 59. Restrições de escopo

Não implementar:

- Cadastro público completo.
- Ativação comercial definitiva.
- Verificação de idade documental.
- Aceites jurídicos definitivos.
- Verificação de e-mail.
- Verificação de WhatsApp.
- Envio de códigos.
- Recuperação de senha.
- Recuperação de conta.
- Códigos de recuperação.
- Alteração de contatos.
- Alteração de senha via API.
- TOTP.
- MFA operacional.
- Login administrativo.
- Sessões administrativas operacionais.
- Bypass de MFA.
- Administração padrão.
- Papéis administrativos definitivos.
- API privada completa.
- VPN.
- Firewall de produção.
- Login social.
- OAuth.
- JWT.
- Bearer tokens para aplicativos móveis.
- Remember me.
- Refresh tokens.
- Gerenciamento de dispositivos.
- Exclusão de contas.
- Auditoria comercial definitiva.
- Publicação de cápsulas.
- Cadastro de depósitos.
- Pagamentos.
- Upload de vídeos.
- Criptografia de memórias.
- Integração com cofre de chaves.
- Gerenciamento de nonces.
- Redis.
- Kubernetes.
- Infraestrutura de STAGING.
- Infraestrutura de PROD.

Não resolver unilateralmente:

- PD-08.
- PD-09.
- PD-12.
- PD-16.
- PD-21.

Não disponibilizar a entrega
para clientes reais.

## 60. Critérios de aceitação

O RF005 será considerado concluído quando:

- [ ] BCrypt estiver configurado corretamente.
- [ ] Senhas não forem armazenadas em texto puro.
- [ ] As credenciais estiverem separadas por domínio.
- [ ] As migrations incrementais estiverem aplicadas.
- [ ] user_sessions estiver implementada.
- [ ] admin_sessions estiver estruturalmente preparada.
- [ ] authentication_rate_limits estiver implementada.
- [ ] Tokens possuírem entropia apropriada.
- [ ] Somente digests forem persistidos.
- [ ] Login público estiver funcional com dados sintéticos.
- [ ] Login por e-mail não verificado for rejeitado.
- [ ] Contas incompletas forem rejeitadas.
- [ ] /auth/me estiver funcional.
- [ ] Logout estiver funcional.
- [ ] Revogação estiver funcional.
- [ ] Expiração absoluta estiver funcional.
- [ ] Expiração por inatividade estiver funcional.
- [ ] Cookies estiverem protegidos.
- [ ] Proteção contra session fixation estiver funcional.
- [ ] Proteção CSRF estiver funcional.
- [ ] Política CORS estiver restrita.
- [ ] Rate limiting estiver funcional.
- [ ] Controles de concorrência estiverem validados.
- [ ] Proteção contra enumeração estiver testada.
- [ ] Sessões funcionarem entre réplicas.
- [ ] Revogação funcionar entre réplicas.
- [ ] Rate limiting funcionar entre réplicas.
- [ ] Limpeza técnica estiver controlada.
- [ ] Nenhum login administrativo estiver disponível.
- [ ] Nenhum bypass de MFA estiver disponível.
- [ ] Nenhuma credencial padrão tiver sido criada.
- [ ] Logs estiverem protegidos.
- [ ] Health checks existentes forem preservados.
- [ ] A autenticação funcionar sem SeaweedFS.
- [ ] A suíte padrão RSpec estiver aprovada.
- [ ] RuboCop estiver aprovado.
- [ ] Brakeman estiver executado.
- [ ] Bundler Audit estiver executado.
- [ ] OpenAPI estiver atualizado e validado.
- [ ] Documentação do banco estiver atualizada.
- [ ] Documentação de segurança estiver criada.
- [ ] Documentação operacional estiver criada.
- [ ] ADR estiver registrado.
- [ ] CHANGELOG estiver atualizado.
- [ ] Nenhuma funcionalidade fora do escopo tiver
      sido implementada.

## 61. Relatório de implementação

Criar:

    docs/rf/RF005.md

O relatório deverá conter:

1. Resumo da implementação.
2. Dependências e versões.
3. Referências oficiais consultadas.
4. Arquitetura de autenticação.
5. Política de senhas.
6. Custo BCrypt utilizado e justificativa.
7. Estrutura das novas tabelas.
8. Migrations.
9. Constraints e índices.
10. Estratégia de tokens.
11. Estratégia de persistência.
12. Política de expiração.
13. Política de revogação.
14. Configuração dos cookies.
15. Proteção CSRF.
16. Política CORS.
17. Controle de tentativas.
18. Identificação confiável de IP.
19. Endpoints implementados.
20. Contrato HTTP.
21. Separação dos domínios.
22. Restrições administrativas.
23. Estratégia de limpeza.
24. Arquivos criados.
25. Arquivos modificados.
26. Testes unitários.
27. Testes de endpoints.
28. Testes de segurança.
29. Testes de concorrência.
30. Testes entre réplicas.
31. Validação das migrations.
32. Resultado da regressão.
33. Resultado do RuboCop.
34. Resultado do Brakeman.
35. Resultado do Bundler Audit.
36. Resultado da validação OpenAPI.
37. Testes não executados e justificativas.
38. Decisões técnicas tomadas.
39. Limitações identificadas.
40. Pendências documentais e comerciais.
41. Checklist dos critérios de aceitação.

Não registrar credenciais ou segredos.

Não declarar como aprovado um teste
que não tenha sido executado.

Não ocultar falhas ou limitações.

Não afirmar que a API está pronta
para operação comercial.

Não iniciar automaticamente o RF006.

## 62. Resultado esperado

Ao concluir o RF005, a Capsule API deverá possuir
uma fundação funcional de autenticação pública
baseada em sessões persistentes e tokens opacos.

Os clientes sintéticos elegíveis deverão conseguir
autenticar-se, consultar sua identidade e encerrar
suas sessões com segurança.

A expiração, revogação e proteção contra tentativas
abusivas deverão funcionar entre múltiplas instâncias.

O domínio administrativo deverá permanecer
independente e sem autenticação operacional
até a implementação dos controles obrigatórios.

O projeto estará preparado para receber os futuros
requisitos de cadastro, verificação de contatos,
recuperação de conta, autenticação multifator
e isolamento administrativo.