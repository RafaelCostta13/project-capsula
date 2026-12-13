# RF010 — Isolamento, autenticação e autorização administrativa

## 1. Identificação

- Projeto: Capsule API
- Requisito: RF010
- Dependências: RF001 a RF009
- Versão de referência: 0.10.0
- Ambiente: DEV/test

## 2. Objetivo

Implementar a infraestrutura de autenticação e autorização
administrativa, estabelecendo isolamento efetivo entre
os processos públicos e privados da Capsule API.

Utilizar o mesmo código-fonte Rails, com processos,
rotas, credenciais, sessões e permissões independentes.

Garantir MFA obrigatório para todos os administradores.

Concluir a etapa inicial de identidade e segurança,
sem antecipar funcionalidades administrativas do
domínio comercial.

## 3. Referências

Seguir o AGENTS.md e consultar a documentação pertinente:

- docs/project/ARCHITECTURE.md.
- docs/project/SECURITY.md.
- docs/project/BUSINESS_RULES.md.
- docs/project/PENDING_DECISIONS.md.
- docs/project/TECHNICAL_REVIEW_BACKLOG.md.
- Documentação de autenticação e MFA dos RF005 a RF009.

Observar especialmente RN-015, RN-016, RN-023,
PD-12 e PD-16.

Utilizar as skills database-documentation e
api-documentation.

Preservar a decisão de autenticação própria.

## 4. Isolamento arquitetural

### 4.1 Processos Rails

Disponibilizar dois processos independentes,
utilizando a mesma aplicação e imagem Docker:

- app: API pública.
- api-internal: API administrativa privada.

Adotar configuração explícita de perfil de execução.

Exemplo:

    API_PROFILE=public
    API_PROFILE=admin

Os nomes são referências e poderão ser ajustados
conforme a estrutura existente.

Configurações ausentes, inválidas ou incompatíveis
deverão impedir a inicialização do processo HTTP.

Não utilizar um perfil combinado que disponibilize
simultaneamente todas as rotas públicas e administrativas.

Preservar a escalabilidade horizontal dos processos.

### 4.2 Isolamento de rotas

Utilizar namespace administrativo:

    /api/v1/admin

As rotas administrativas não deverão ser registradas
no processo público.

O processo administrativo não deverá registrar
rotas de autenticação, cadastro, recuperação ou
operações exclusivas dos clientes.

Permitir somente endpoints técnicos comuns
explicitamente autorizados, como liveness e readiness.

Não considerar suficiente proteger rotas administrativas
apenas com autenticação em controllers.

A separação deverá ocorrer no carregamento das rotas
e possuir verificações complementares de autorização.

Não permitir alteração do perfil mediante cabeçalhos,
parâmetros HTTP ou informações fornecidas pelo cliente.

### 4.3 Docker e redes

Ajustar Docker Compose para representar:

- API pública.
- API administrativa.
- PostgreSQL.
- Workers conforme suas responsabilidades.
- Redes segmentadas.
- Credenciais específicas por serviço.

A API administrativa não deverá compartilhar a
exposição pública da API de clientes.

Caso seja necessário acesso HTTP pelo desenvolvedor,
utilizar binding local explícito no ambiente DEV.

Não expor PostgreSQL, interfaces de filas ou serviços
internos desnecessariamente.

Preservar a arquitetura de armazenamento existente.

Não instalar WireGuard, configurar VPS reais ou
definir regras definitivas de firewall neste RF.

Documentar a futura integração com VPN e infraestrutura
privada prevista na arquitetura oficial.

### 4.4 Segregação PostgreSQL

Implementar credenciais distintas para:

- Processo público.
- Processo administrativo.
- Execução de migrations e manutenção estrutural.
- Workers conforme suas responsabilidades.

Definir uma matriz de acesso efetivo por tabela,
sequência, função e operação necessária.

As credenciais operacionais não deverão possuir:

- SUPERUSER.
- CREATEROLE.
- CREATEDB.
- BYPASSRLS.
- Propriedade das tabelas da aplicação.
- Permissões de alteração estrutural do schema.
- Capacidade de assumir o papel privilegiado de migration.

Revogar permissões implícitas incompatíveis,
inclusive grants concedidos a PUBLIC.

O processo público não poderá consultar, criar,
alterar ou excluir:

- Identidades administrativas.
- Sessões administrativas.
- Credenciais MFA administrativas.
- Códigos administrativos de recuperação.
- Contextos administrativos de autenticação.
- Registros administrativos de auditoria.

A API administrativa deverá receber somente os
privilégios necessários às operações deste RF.

Não conceder acesso irrestrito às credenciais,
segredos ou dados privados dos clientes.

Preparar evolução incremental das permissões conforme
novas funcionalidades administrativas forem implementadas.

Tratar explicitamente o acesso às tabelas compartilhadas,
incluindo Solid Queue, rate limiting e manutenção técnica.

Não permitir que a fila compartilhada se torne uma
rota indireta para execução de jobs privilegiados.

Quando houver operações administrativas assíncronas,
isolar sua autoridade de execução da autoridade dos
workers públicos.

Não considerar nomes de filas, isoladamente,
uma fronteira de segurança.

Os comandos de migration, provisionamento e bootstrap
deverão executar com credenciais específicas,
indisponíveis aos processos HTTP.

Garantir que tabelas futuras não recebam permissões
operacionais amplas automaticamente.

Preservar os fluxos públicos implementados anteriormente.

## 5. Identidades administrativas

### 5.1 Contas independentes

Utilizar a estrutura admin_users criada anteriormente.

Preservar a separação entre:

- users: clientes.
- admin_users: administradores.

Não implementar promoção automática de cliente
para administrador.

A coincidência de UUID, e-mail ou senha entre os
dois domínios não deverá estabelecer qualquer vínculo
ou autorização entre eles.

Representar explicitamente o estado administrativo,
permitindo distinguir pelo menos:

- Provisionamento pendente.
- Conta habilitada.
- Conta desabilitada.

O Codex poderá definir a nomenclatura final.

### 5.2 Provisionamento

Não disponibilizar cadastro administrativo público
ou endpoint genérico de criação de administradores.

Implementar comando operacional controlado para:

- Criar uma identidade administrativa.
- Configurar suas credenciais iniciais.
- Atribuir as permissões iniciais autorizadas.
- Desabilitar uma identidade administrativa.

O provisionamento deverá utilizar credencial
operacional específica, não disponível na API pública.

Reutilizar a política de senha BCrypt do RF005.

Não incluir senhas padrão, contas administrativas
automáticas, credenciais fixas ou seeds privilegiados.

Não transmitir senhas por argumentos de linha de comando,
logs, histórico do shell ou arquivos versionados.

Utilizar entrada segura e não exibida para segredos.

A credencial inicial deverá permitir somente o
processo restrito de primeiro acesso.

Exigir substituição da senha inicial antes da
emissão da primeira sessão administrativa completa.

Registrar o provisionamento e a desabilitação
no mecanismo de auditoria.

Não implementar gestão comercial de administradores
neste requisito.

### 5.3 Desabilitação

Permitir desabilitação por procedimento operacional.

Revogar atomicamente:

- Sessões administrativas.
- Contextos intermediários.
- Autorizações temporárias.
- Configurações pendentes de autenticação.

Uma conta desabilitada não poderá concluir
autenticação ou executar operações administrativas.

Preservar sua identidade histórica e os vínculos
com registros de auditoria.

Não excluir fisicamente administradores.

## 6. Autenticação administrativa

### 6.1 Credenciais primárias

Implementar login por e-mail e senha no processo
administrativo.

Reutilizar os componentes seguros do RF005
quando tecnicamente apropriado.

Manter independentes:

- Identidades.
- Credenciais.
- Cookies.
- Sessões.
- Contextos intermediários.
- Escopos de rate limiting.
- Configurações de segurança.

Aplicar respostas genéricas para credenciais
inválidas e contas inelegíveis.

Não aceitar credenciais de clientes.

A autenticação primária nunca deverá emitir
isoladamente uma sessão administrativa completa.

### 6.2 Primeiro acesso e ativação de MFA

Administradores sem MFA configurado deverão
receber exclusivamente contexto restrito de
provisionamento.

Esse contexto permitirá somente:

- Substituir a senha inicial.
- Configurar o dispositivo autenticador.
- Confirmar a ativação do MFA.
- Encerrar o contexto.

A configuração inicial deverá exigir uma autorização
de provisionamento independente da senha inicial,
aleatória, de alta entropia, temporária e de uso único.

Disponibilizar essa autorização por procedimento
operacional seguro, sem endpoint público de recuperação.

Não permitir que alguém que conheça apenas a
senha inicial possa cadastrar seu próprio autenticador.

Reutilizar a implementação TOTP do RF009,
mantendo credenciais administrativas independentes.

Após confirmar a ativação do MFA:

- Invalidar o contexto de provisionamento.
- Consumir a autorização inicial.
- Gerar códigos administrativos de recuperação.
- Exigir novo login completo.

O contexto restrito não poderá executar nenhuma
operação administrativa de negócio.

### 6.3 MFA obrigatório

Aplicar TOTP obrigatoriamente a todos os administradores.

Reutilizar o perfil criptográfico do RF009.

Não implementar:

- Desativação de MFA administrativo.
- Administrador isento de MFA.
- Senha mestra de acesso.
- Modo de emergência sem autenticação multifator.
- Bypass por configuração de ambiente.
- Bypass por função ou nível de privilégio.

A indisponibilidade do mecanismo MFA deverá
impedir novas autenticações administrativas.

Utilizar chave de cifragem TOTP dedicada ao domínio
administrativo, independente das chaves dos clientes
e da criptografia das cápsulas.

### 6.4 Códigos de recuperação de MFA

Disponibilizar códigos administrativos de recuperação
com as garantias criptográficas do RF009.

Exigir senha válida e código de recuperação de uso
único para concluir a autenticação alternativa.

Uma sessão administrativa obtida mediante código
de recuperação deverá ser limitada à recuperação
da credencial MFA.

Não conceder autorização administrativa de negócio
até que o novo autenticador seja configurado e
um login completo com TOTP seja realizado.

A substituição deverá:

- Preservar a credencial anterior até a confirmação.
- Invalidar os códigos anteriores.
- Gerar novos códigos.
- Revogar sessões e contextos existentes.
- Registrar o evento em auditoria.

Não implementar recuperação administrativa baseada
apenas em e-mail ou em uma redefinição de senha.

A perda de todos os fatores deverá bloquear o acesso,
aguardando procedimento excepcional futuro.

### 6.5 Sessões administrativas

Utilizar a estrutura admin_sessions existente,
evoluindo-a conforme necessário.

Emitir sessão completa somente após:

- Validação das credenciais primárias.
- Validação TOTP.
- Verificação da identidade habilitada.
- Confirmação da política administrativa vigente.

Persistir somente digests dos tokens.

Adotar inicialmente:

- Validade absoluta: oito horas.
- Inatividade: quinze minutos.
- Contexto intermediário MFA: cinco minutos.
- Limites complementares de tentativas e solicitações.

Manter registro de mfa_verified_at.

Utilizar cookies próprios, host-only, CSRF,
Origin, CORS e no-store.

Preservar HttpOnly e Secure conforme a política
de transporte existente.

Não permitir que sessões administrativas sejam
aceitas pela API pública ou vice-versa.

Aplicar revogação e revalidação do estado
administrativo nas requisições autenticadas.

### 6.6 Alteração de credenciais

Permitir alteração de senha administrativa mediante:

- Sessão administrativa válida.
- Senha atual.
- TOTP recente, vinculado à operação.

Revogar sessões anteriores após confirmação.

Permitir substituição do autenticador utilizando
procedimento seguro equivalente ao RF009,
sem possibilidade de desativação do MFA.

Renovação dos códigos deverá exigir autenticação
recente por senha e TOTP.

Todas as alterações deverão ser auditadas.

Não implementar recuperação excepcional de senha
administrativa neste requisito.

## 7. Autorização administrativa

### 7.1 Negação por padrão

Implementar camada reutilizável de autorização
administrativa.

Toda operação protegida deverá exigir:

- Processo administrativo.
- Identidade administrativa habilitada.
- Sessão administrativa válida.
- MFA devidamente comprovado.
- Permissão explícita para a operação.

Operações sem política de autorização definida
deverão ser negadas.

Não confiar em permissões apresentadas pelo frontend.

### 7.2 Permissões iniciais

Definir uma estrutura extensível de papéis
e permissões, adequada ao escopo atual.

Evitar a implementação antecipada de um sistema
complexo de gerenciamento de permissões.

Disponibilizar somente as permissões necessárias
à autenticação, consulta da própria identidade
e gestão da própria segurança administrativa.

Não criar autorização genérica de acesso irrestrito
aos recursos da aplicação.

Não implementar permissões comerciais fictícias
para funcionalidades ainda inexistentes.

Documentar como novos RFs deverão declarar
suas permissões administrativas.

### 7.3 Operações sensíveis

Preparar mecanismo reutilizável de reautenticação
administrativa por senha e MFA.

As provas deverão ser:

- Temporárias.
- Vinculadas à sessão.
- Vinculadas à identidade e à finalidade.
- Inutilizáveis após revogação.
- Protegidas contra reutilização indevida.

O mecanismo deverá permitir proteção futura de:

- Alterações sensíveis de cápsulas.
- Operações financeiras.
- Autorizações de exclusão.
- Gestão de permissões.
- Procedimentos críticos de segurança.

Não implementar essas funcionalidades neste RF.

## 8. Auditoria administrativa

Criar infraestrutura persistente de auditoria
para registrar eventos administrativos sensíveis.

Contemplar inicialmente:

- Provisionamento.
- Desabilitação de identidade.
- Autenticação concluída.
- Falhas relevantes de autenticação.
- Ativação de MFA.
- Uso de código de recuperação.
- Substituição de autenticador.
- Alteração de senha.
- Renovação dos códigos.
- Revogação de sessões.
- Negação relevante de autorização.

Registrar informações suficientes para
rastreabilidade:

- Identificador do evento.
- Identidade administrativa, quando conhecida.
- Tipo de ator e origem operacional.
- Ação.
- Resultado.
- Recurso afetado, quando aplicável.
- Instante UTC.
- Identificador de correlação.
- Metadados mínimos permitidos.

Não armazenar:

- Senhas.
- Tokens.
- Segredos TOTP.
- Códigos de recuperação.
- Conteúdo privado.
- Cargas integrais de requisições.

Proteger registros de auditoria contra alteração
ou exclusão pelas credenciais operacionais.

A API pública não deverá acessar a auditoria
administrativa.

As operações administrativas sensíveis bem-sucedidas
deverão possuir registro de auditoria consistente
com a respectiva transação.

Falhas de persistência da auditoria não poderão
permitir a conclusão silenciosa de uma operação
que obrigatoriamente exige registro.

Controlar o volume de eventos de falha para evitar
abuso de armazenamento.

Não declarar a auditoria inviolável contra operadores
privilegiados do PostgreSQL.

Registrar a futura necessidade de armazenamento
externo e proteção adicional dos registros críticos.

## 9. Contratos HTTP

Disponibilizar operações administrativas para:

- Login.
- Conclusão de MFA.
- Configuração inicial de MFA.
- Consulta da própria identidade.
- Logout.
- Alteração de senha.
- Substituição do autenticador.
- Renovação de códigos de recuperação.
- Reautenticação para operações sensíveis.

Utilizar o namespace:

    /api/v1/admin

O Codex deverá definir a organização final
dos endpoints, mantendo consistência com a API.

Atualizar o OpenAPI, identificando claramente
os contratos públicos e administrativos.

Não disponibilizar documentação administrativa
interativa pelo processo público.

Preservar os contratos públicos existentes.

## 10. Fora do escopo

Não implementar:

- Frontend Capsule Admin.
- Cadastro público de administradores.
- Login social.
- Desativação de MFA administrativo.
- Recuperação excepcional sem fatores válidos.
- Gestão completa de papéis e permissões por interface.
- Operações comerciais de cápsulas.
- Gestão financeira.
- Consulta de vídeos ou memórias privadas.
- Abertura antecipada de cápsulas.
- Exclusão de conteúdo.
- Configuração de VPS reais.
- Implantação de VPN.
- Homologação completa de produção.

Não ratificar unilateralmente PD-12 ou PD-16.

## 11. Testes e critérios de aceitação

Seguir a estratégia de testes do AGENTS.md.

Implementar testes unitários e automatizados
para os comportamentos adicionados ou modificados.

Validar especialmente:

- Provisionamento administrativo controlado.
- Isolamento das identidades.
- Primeiro acesso sem privilégios administrativos.
- Autorização independente de provisionamento.
- Obrigatoriedade do MFA.
- Ausência de caminhos de bypass.
- Sessões independentes.
- Expiração e revogação.
- Desabilitação de administradores.
- Recuperação restrita do autenticador.
- Concorrência e consumo único de provas.
- Negação por padrão.
- Auditoria consistente com operações sensíveis.
- Ausência de exposição de segredos.

Executar testes de integração PostgreSQL utilizando
as credenciais reais de cada função.

Comprovar que:

- A credencial pública não acessa tabelas
  administrativas protegidas.
- As credenciais operacionais não executam DDL.
- As credenciais não assumem papéis privilegiados.
- As permissões necessárias continuam funcionais.
- A auditoria não pode ser alterada ou excluída
  pelas credenciais operacionais.
- A infraestrutura compartilhada não permite
  execução indireta de operações administrativas.

Executar ensaio real com API pública e API
administrativa em processos separados.

Comprovar:

- Ausência das rotas administrativas no processo público.
- Ausência das rotas exclusivas de clientes
  no processo administrativo.
- Isolamento de cookies, contextos e sessões.
- Perfis incompatíveis recusados na inicialização.
- Separação efetiva das credenciais.
- Liveness e readiness dos processos.
- Preservação dos fluxos públicos.

Utilizar conexões PostgreSQL independentes para
validar concorrência nas operações administrativas.

Validar migrations, grants, bootstrap idempotente,
configurações Docker Compose e contratos OpenAPI.

Executar regressão padrão e verificações de
qualidade e segurança pertinentes.

Não repetir testes especializados de SeaweedFS,
Video Lab ou criptografia das cápsulas sem impacto.

Caso a alteração das permissões ou workers afete
a camada de armazenamento, executar somente
as validações de integração necessárias.

Preservar todas as verificações obrigatórias da CI.

Critérios de aceitação:

- [ ] API pública e administrativa independentes.
- [ ] Rotas administrativas ausentes da API pública.
- [ ] Identidades administrativas independentes.
- [ ] Provisionamento seguro e sem cadastro público.
- [ ] Primeiro acesso restrito.
- [ ] MFA obrigatório sem bypass.
- [ ] Sessões administrativas independentes.
- [ ] Recuperação de MFA sem acesso administrativo indevido.
- [ ] Desabilitação e revogação funcionais.
- [ ] Credenciais PostgreSQL segregadas.
- [ ] Infraestrutura de filas sem caminho indireto
      para execução administrativa privilegiada.
- [ ] Autorização por negação padrão.
- [ ] Auditoria administrativa funcional e protegida.
- [ ] Testes de isolamento real aprovados.
- [ ] Regressão pública aprovada.
- [ ] Banco, OpenAPI e documentação sincronizados.

## 12. Backlog de revisão técnica

Atualizar:

    docs/project/TECHNICAL_REVIEW_BACKLOG.md

Revisar RT-010, referente à segregação das
credenciais PostgreSQL.

Registrar as evidências obtidas neste RF e
manter pendentes as validações de produção.

Complementar o registro existente referente à:

    Perda da chave de cifragem TOTP

Não criar duplicidade caso o assunto já esteja
registrado entre RT-023 e RT-027.

Classificar como prioridade crítica e requisito
obrigatório antes da homologação de produção.

Contemplar:

- Perda das chaves TOTP públicas e administrativas.
- Backup seguro e criptografado.
- Redundância dos backups.
- Controle de acesso.
- Recuperação após perda completa da infraestrutura.
- Rotação de chaves.
- Preservação das credenciais TOTP existentes.
- Independência da MASTER e das Capsule Keys.
- Recuperação excepcional sem bypass do MFA administrativo.
- Testes reais de restauração.

Critério de encerramento:

Comprovar mediante teste de recuperação de desastre
que as chaves e credenciais TOTP podem ser restauradas
com segurança, preservando a autenticação legítima
e a obrigatoriedade do MFA administrativo.

Registrar também, quando ainda não contemplados:

- Continuidade operacional com perda de administradores.
- Recuperação excepcional de credenciais administrativas.
- Auditoria externa e proteção contra adulteração.
- Homologação das redes privadas e VPN.
- Rotação das credenciais PostgreSQL.
- Compatibilidade de versões durante implantação.

Não resolver antecipadamente esses itens,
salvo quando afetarem diretamente as garantias
necessárias deste RF.

## 13. Documentação e relatório

Utilizar as skills pertinentes para documentar
as alterações no banco e na API.

Documentar:

- Arquitetura dos processos públicos e privados.
- Matriz de permissões PostgreSQL.
- Perfis de execução.
- Redes e exposição dos serviços.
- Provisionamento administrativo.
- Primeiro acesso.
- MFA administrativo.
- Sessões e autorização.
- Auditoria.
- Procedimentos operacionais DEV.
- Limitações e condições para produção.

Registrar as decisões arquiteturais relevantes
em ADR.

Atualizar README e CHANGELOG.

Criar:

    docs/rf/RF010.md

Apresentar:

- Resumo da implementação.
- Decisões técnicas.
- Alterações no banco e nos processos.
- Matriz efetiva de permissões.
- Evidências de isolamento.
- Arquivos criados e modificados.
- Testes executados e resultados.
- Validações postergadas e justificativas.
- Limitações e riscos.
- Atualizações do backlog.
- Checklist de aceitação.

Não declarar testes não executados como aprovados.

Não iniciar automaticamente o RF011.