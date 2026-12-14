# RF020 — Custódia e Provisionamento das Capsule Keys

## 1. Identificação

- Projeto: Capsule API.
- Requisito: RF020.
- Versão da aplicação: 0.20.0.
- Versão OpenAPI administrativo: 1.13.0.
- Dependência: RF019 concluído.
- Ambiente de implementação: DEV e TEST.

## 2. Objetivo

Implementar o provisionamento manual e o armazenamento
seguro das Capsule Keys.

Cada cápsula possuirá uma única chave operacional de
256 bits, derivada previamente pelo Capsule Key Manager
offline.

A Capsule API deverá receber essa chave por uma operação
administrativa autorizada, encapsulá-la utilizando uma KEK
independente e armazenar exclusivamente sua representação
protegida no PostgreSQL.

O sistema deverá preservar a associação entre a chave
operacional e os parâmetros históricos definidos no RF019.

Não implementar a criptografia das memórias neste RF.

## 3. Documentação de referência

Consultar AGENTS.md, as skills aplicáveis e os documentos:

- CAPSULE_KEY_CUSTODY.md
- CAPSULE_API_INTEGRATION.md
- CRYPTOGRAPHIC_CONTRACT.md
- KEY_DERIVATION.md
- KEY_RECOVERY.md
- CAPSULE_PARAMETERS_FORMAT.md
- SECURITY.md
- ARCHITECTURE.md
- PENDING_DECISIONS.md

Preservar os contratos e os vetores criptográficos
existentes.

As decisões complementares deste RF deverão ser
documentadas sem declarar a homologação de produção.

## 4. Modelo criptográfico

Manter a hierarquia:

MASTER:
- 32 bytes.
- Exclusivamente offline.
- Utilizada para derivar as Capsule Keys.
- Nunca recebida pela Capsule API.

Capsule Key:
- 32 bytes.
- Uma por cápsula.
- Derivada externamente por HKDF-SHA256.
- Representação hexadecimal canônica de 64 caracteres.
- Responsável pela futura criptografia de todos os
  vídeos e mensagens da respectiva cápsula.

KEK:
- Key Encryption Key.
- 32 bytes.
- Gerada independentemente da MASTER.
- Exclusiva para encapsulamento das Capsule Keys.
- Não utilizada para criptografar vídeos ou mensagens.

Algoritmo de encapsulamento:
- AES-256-KWP.
- RFC 5649.
- NIST SP 800-38F.

Não modificar a derivação HKDF v1.

Não introduzir chaves individuais por usuário,
vídeo, mensagem ou depósito.

## 5. Geração e instalação da KEK

A KEK deverá ser gerada por CSPRNG.

Implementar um procedimento administrativo offline
simples para geração de uma KEK de 32 bytes.

Preferir mecanismos existentes de OpenSSL ou Ruby,
sem desenvolver uma aplicação adicional.

O procedimento deverá:

- Gerar exatamente 32 bytes aleatórios.
- Gravar diretamente em arquivo protegido.
- Utilizar permissões restritas.
- Recusar sobrescrita de arquivo existente.
- Não imprimir a KEK no terminal.
- Não transferir a KEK por argumentos de comando.
- Não depender da MASTER.
- Não depender de uma conexão com o PostgreSQL.

Documentar como gerar, instalar, proteger e realizar
backup do arquivo.

Utilizar inicialmente o formato binário bruto de
32 bytes.

Não aceitar arquivos com tamanho diferente.

A geração será realizada explicitamente pelo operador.

Não gerar uma nova KEK automaticamente durante:

- Startup da aplicação.
- Execução de migrations.
- Inicialização de containers.
- Reinício de workers.
- Falhas de leitura do arquivo existente.

A perda ou indisponibilidade da KEK não poderá
resultar na geração automática de uma substituta.

## 6. Configuração da KEK

Adicionar configurações não secretas:

- CAPSULE_KEK_FILE
- CAPSULE_KEK_ID

CAPSULE_KEK_FILE identifica o caminho do arquivo.

CAPSULE_KEK_ID identifica a versão operacional da KEK.

O identificador da KEK não representa seus bytes,
um fragmento ou uma prova de sua identidade.

Manter configuração explícita e independente
por ambiente.

A KEK utilizada em TEST deverá ser sintética e
independente da KEK de DEV.

A operação em STAGING e PROD permanecerá bloqueada
até autorização e homologação próprias.

Validar:

- Existência do arquivo.
- Possibilidade de leitura.
- Tipo de arquivo permitido.
- Tamanho exato de 32 bytes.
- Permissões de acesso adequadas.
- Identificador da KEK válido.
- Compatibilidade com o ambiente configurado.

A ausência ou invalidade da KEK deverá impedir
operações de provisionamento e encapsulamento.

Não impedir o funcionamento de funcionalidades
sem dependência criptográfica.

## 7. Proteção da KEK

Disponibilizar a KEK somente aos processos autorizados,
mediante arquivo secreto montado em modo somente leitura.

A KEK não deverá ser disponibilizada à API pública,
aos workers genéricos de mídia ou ao PostgreSQL.

Não armazenar a KEK em:

- Git.
- Código-fonte.
- Arquivos .env.
- Imagens Docker.
- Banco de dados.
- Logs.
- Fixtures versionadas com material real.
- Argumentos de linha de comando.
- Variáveis de ambiente contendo seus bytes.
- Backups convencionais do PostgreSQL.

Os arquivos de exemplo deverão conter somente caminhos,
identificadores e instruções de configuração.

Verificar que o mecanismo de montagem utilizado
funciona com os usuários não privilegiados dos
containers existentes.

Não enfraquecer as permissões do arquivo para
contornar problemas de acesso no Docker.

Documentar a proteção contra exposição por dumps,
swap, ferramentas de diagnóstico e acesso privilegiado.

Não declarar que Ruby ou OpenSSL garantem a eliminação
integral de todas as cópias da chave em memória.

## 8. Encapsulamento das Capsule Keys

Utilizar AES-256-KWP por meio de biblioteca
criptográfica consolidada.

Verificar inicialmente o suporte efetivo da versão
Ruby/OpenSSL existente no projeto ao algoritmo.

Não implementar manualmente o algoritmo RFC 5649.

Não substituir silenciosamente AES-256-KWP por
AES-CBC, AES-GCM ou outro algoritmo.

Caso a biblioteca existente não ofereça suporte seguro,
registrar o bloqueio técnico e não persistir material
desprotegido.

O encapsulamento deverá proteger simultaneamente:

- Capsule Key.
- Environment.
- Master ID.
- UUID da cápsula.
- Salt.
- Crypto version.
- Key generation.

Não encapsular exclusivamente os bytes da Capsule Key
sem vincular sua associação histórica.

AES-KWP não utiliza AAD externo.

A associação histórica deverá fazer parte do próprio
conteúdo encapsulado.

## 9. Formato interno do encapsulamento

Criar um formato interno versionado e determinístico
para serialização dos dados encapsulados.

Formato proposto:

| Campo | Tamanho |
| --- | --- |
| Magic literal "CPKW" | 4 bytes |
| Wrap format version | 1 byte |
| Environment | 1 byte |
| Capsule UUID | 16 bytes |
| Salt | 32 bytes |
| Crypto version | 4 bytes |
| Key generation | 4 bytes |
| Master ID length | 2 bytes |
| Master ID UTF-8 | 1 a 256 bytes |
| Capsule Key | 32 bytes |

Convenções:

- Wrap format version: 1.
- Environment DEV: 1.
- Environment STAGING: 2.
- Environment PROD: 3.
- Inteiros em ordem de rede, unsigned big-endian.
- UUID binário de 16 bytes.
- Salt binário de 32 bytes.
- Master ID sem trim ou normalização Unicode.
- Capsule Key binária de 32 bytes.

O conteúdo interno terá entre 97 e 352 bytes.

O parser deverá rejeitar:

- Magic inválido.
- Versões desconhecidas.
- Ambientes inválidos.
- Comprimentos inconsistentes.
- Campos truncados.
- Bytes adicionais.
- UUID inválido.
- Master ID incompatível com RF019.
- Versões criptográficas não suportadas.

O formato será exclusivo da custódia operacional.

Não modificar o envelope AES-GCM das memórias
nem o formato público RF008.

## 10. Recuperação interna da Capsule Key

Implementar um serviço interno de unwrap.

O serviço deverá:

1. Receber a referência autorizada da cápsula.
2. Localizar os parâmetros históricos.
3. Recuperar o registro encapsulado.
4. Selecionar a KEK correspondente.
5. Executar AES-KWP unwrap.
6. Validar a estrutura interna recuperada.
7. Comparar todos os parâmetros encapsulados com
   os parâmetros históricos esperados.
8. Disponibilizar os 32 bytes exclusivamente ao
   chamador interno autorizado.

Qualquer divergência deverá resultar em falha segura.

Não liberar resultados parciais.

Não retornar uma chave quando:

- A KEK estiver incorreta.
- O ciphertext estiver adulterado.
- A associação histórica for divergente.
- O registro pertencer a outra cápsula.
- O algoritmo ou formato não for reconhecido.

Os objetos internos contendo a chave não deverão
expor seus bytes em inspect, serialização JSON
ou representação automática.

O serviço será exercitado em testes controlados.

Não disponibilizar endpoint HTTP para unwrap.

Não liberar o serviço para criptografia operacional
de vídeos neste requisito.

## 11. Identidade efetiva da chave

Garantir que uma mesma Capsule Key não seja
provisionada indevidamente em duas cápsulas.

A identidade deverá considerar os bytes efetivos
da chave, e não somente:

- UUID.
- Master ID.
- Geração.
- Identificador da KEK.
- Ciphertext encapsulado.

Implementar um índice interno de identidade
utilizando HMAC-SHA256.

Utilizar um segredo independente da MASTER,
da KEK e das Capsule Keys.

Denominação interna sugerida:

CAPSULE_KEY_IDENTITY_SECRET_FILE

O segredo deverá possuir 32 bytes e seguir as mesmas
regras de proteção, geração, instalação e backup
aplicadas aos arquivos de segredos criptográficos.

Calcular a identidade com:

HMAC-SHA256(
  identity_secret,
  literal ASCII "capsule/key-identity/v1" +
  byte 0x00 +
  Capsule Key binária
)

Não incluir UUID ou outros parâmetros da cápsula
nessa entrada, pois isso impediria identificar
a reutilização dos mesmos bytes entre cápsulas.

Armazenar somente o resultado binário de 32 bytes.

Aplicar unicidade no PostgreSQL.

Não expor a identidade em respostas HTTP,
logs, auditorias ou interfaces administrativas.

O segredo de identidade deverá permanecer estável
durante mudanças futuras da KEK.

Não implementar rotação automática desse segredo.

A perda ou alteração indevida do segredo deverá
impedir novos provisionamentos até reconciliação
segura das identidades existentes.

Utilizar um mecanismo de verificação de continuidade
dos segredos configurados, sem expor seus bytes.

Não permitir inicialização silenciosa de um novo
segredo sobre um cofre existente.

O isolamento entre DEV, TEST, STAGING e PROD
dependerá também da utilização de MASTERs independentes.

Não afirmar que índices HMAC independentes permitem
detectar chaves duplicadas entre bancos e ambientes
isolados.

O RF021 deverá considerar a identidade efetiva
da chave no controle dos nonces.

## 12. Persistência no PostgreSQL

Criar a tabela:

capsule_operational_keys

Estrutura mínima:

- id: UUID.
- capsule_key_parameter_id: UUID.
- wrapped_key: bytea.
- key_identity: bytea.
- kek_id: texto.
- wrap_algorithm: texto.
- wrap_format_version: inteiro.
- created_at: timestamp.

Utilizar a associação com capsule_key_parameters
definida no RF019.

Não duplicar desnecessariamente os parâmetros
históricos em colunas adicionais.

A estrutura encapsulada continuará contendo
a associação histórica autenticada.

Implementar:

- Chave primária UUID.
- NOT NULL nos campos obrigatórios.
- FK restritiva para capsule_key_parameters.
- Unicidade de capsule_key_parameter_id.
- Unicidade de key_identity.
- Key identity com exatamente 32 bytes.
- Wrap algorithm igual a "AES-256-KWP".
- Wrap format version igual a 1.
- Identificador da KEK válido.
- Wrapped key não vazio.
- Comprimento compatível com o formato KWP v1.

A migration não deverá gerar KEKs, Capsule Keys
ou segredos de identidade.

Não realizar provisionamento automático de
cápsulas existentes.

Não armazenar a Capsule Key original em nenhuma
coluna do PostgreSQL.

## 13. Imutabilidade

Após a persistência, o registro operacional
não poderá ser alterado ou excluído pelos
papéis de execução.

Proteger:

- Associação histórica.
- Identidade efetiva da chave.
- Material encapsulado.
- Identificador da KEK.
- Versão do encapsulamento.
- Data original do cadastro.

Aplicar proteção no PostgreSQL e na aplicação,
seguindo o padrão do RF019.

Não conceder UPDATE, DELETE ou TRUNCATE aos
papéis operacionais.

Impedir rollback destrutivo da migration quando
existirem chaves provisionadas.

A rotação de KEK e a recuperação controlada do
cofre exigirão procedimentos próprios futuros.

Não implementar uma rota genérica de substituição.

## 14. Confirmação da chave cadastrada

Distinguir os seguintes conceitos:

- Chave com formato válido.
- Chave encapsulada corretamente.
- Chave recuperável pela KEK.
- Chave associada aos parâmetros históricos.
- Chave confirmada criptograficamente.

O sucesso das quatro primeiras verificações
não comprova que a Capsule Key foi derivada
da MASTER correta.

Não utilizar o sucesso de wrap e unwrap como
prova de origem da Capsule Key.

Não cifrar e decifrar um conteúdo com a própria
chave recém-cadastrada e declarar sua origem
confirmada.

Não utilizar um nonce GCM fixo para confirmação.

A chave provisionada neste RF deverá permanecer
com confirmação criptográfica pendente.

Expor um estado administrativo equivalente a:

provisioned_unconfirmed

O estado não deverá ser configurável pelo cliente.

Não implementar um endpoint que permita marcar
uma chave como confirmada mediante simples
declaração administrativa.

A confirmação independente deverá ser definida
antes de permitir criptografias de memórias reais.

Preservar o contrato de recuperação do Key Manager,
que utiliza referência histórica autenticada
quando disponível.

Não confundir a confirmação inicial de uma nova
cápsula com a recuperação de uma cápsula histórica.

Registrar a definição do procedimento de confirmação
inicial como pendência bloqueante da utilização
criptográfica operacional.

## 15. Cadastro administrativo manual

Implementar operação no namespace administrativo:

POST /api/v1/admin/capsules/:id/crypto/key

O endpoint receberá a Capsule Key em hexadecimal
e os parâmetros históricos necessários para
conferência da associação.

Utilizar o seguinte objeto JSON:

{
  "format_version": 1,
  "environment": "DEV",
  "master_id": "identificador-sintetico",
  "capsule_uuid": "00112233-4455-4677-8899-aabbccddeeff",
  "salt": "202122232425262728292a2b2c2d2e2f303132333435363738393a3b3c3d3e3f",
  "crypto_version": 1,
  "key_generation": 1,
  "capsule_key": "<64 caracteres hexadecimais>"
}

O valor ilustrativo de capsule_key acima não é
uma chave válida nem deverá ser utilizado como fixture.

Validar estritamente:

- Objeto JSON único.
- UTF-8 sem BOM.
- Tamanho máximo de 4096 bytes.
- Ausência de campos extras.
- Ausência de campos duplicados.
- Tipos exatos.
- Valores históricos correspondentes ao RF019.
- Capsule Key com exatamente 64 caracteres
  hexadecimais minúsculos.
- Preservação dos zeros iniciais.

Não aceitar:

- Chaves de comprimento incorreto.
- Valores com prefixo 0x.
- Espaços na representação hexadecimal.
- Base64.
- MASTER como campo declarado.
- KEK como campo declarado.
- JSON RF008 sem a chave operacional.
- Dados históricos divergentes.

Não afirmar que a API consegue distinguir pelos
bytes uma MASTER de uma Capsule Key quando ambas
possuem 32 bytes.

Essa distinção depende do procedimento offline
e da confirmação criptográfica independente.

O JSON de provisionamento será um formato secreto
distinto do JSON público RF008.

## 16. Importação manual

Definir o formato do arquivo secreto de importação
como o mesmo objeto JSON da seção 15.

Não criar um endpoint multipart adicional.

A futura interface Capsule Admin poderá:

- Receber os dados por preenchimento manual.
- Ler localmente um arquivo de provisionamento.
- Conferir a cápsula selecionada.
- Enviar o mesmo objeto JSON ao endpoint.

Não desenvolver a interface gráfica neste RF.

Não exigir alterações no Capsule Key Manager.

Documentar como preparar o provisionamento usando
a Capsule Key obtida explicitamente do software
offline e os parâmetros históricos exportados.

Preferir a inserção manual para evitar arquivos
secretos persistentes desnecessários.

Não implementar exportação de arquivos secretos
pela Capsule API.

O formato deverá ser registrado separadamente do
contrato RF008, com identificação de versão própria.

A futura interface administrativa deverá evitar:

- Persistência em localStorage ou sessionStorage.
- Autocomplete de campos secretos.
- Telemetria contendo a chave.
- Gravação de sessão.
- Cache do conteúdo secreto.
- Upload para serviços intermediários.
- Exposição desnecessária no clipboard.

Não declarar que a chave nunca passa por um navegador:
o provisionamento manual futuro necessariamente
a disponibilizará temporariamente ao cliente
administrativo autorizado.

O navegador público não participará desse fluxo.

## 17. Autorização administrativa

Criar permissões distintas:

- capsules.crypto_keys.provision
- capsules.crypto_keys.status.read

Não conceder implicitamente essas permissões
a todos os administradores.

Associar explicitamente aos papéis autorizados
conforme a política existente.

Para provisionar, exigir:

- Sessão administrativa válida.
- MFA administrativo concluído.
- Permissão específica.
- Origem autorizada.
- Proteção CSRF.
- Confirmação recente de senha e TOTP.
- Prova vinculada à operação e à cápsula.
- Utilização única da prova.

Reaproveitar a infraestrutura de confirmação
sensível existente.

Criar uma finalidade específica equivalente a:

capsule_key_provision

Não reutilizar provas de atualização de preço,
publicação ou outras finalidades administrativas.

Realizar o consumo da autorização e o registro
do provisionamento de forma consistente com a
transação e os mecanismos existentes.

Não incluir a Capsule Key nos dados persistidos
da prova administrativa.

## 18. Segregação de processos e papéis

Manter o monolito Rails e a mesma base de código.

Implementar uma fronteira privada de execução
para operações criptográficas autorizadas.

Não disponibilizar a KEK ao processo público
ou ao processo administrativo de uso rotineiro
apenas por conveniência.

Se necessário, adicionar um perfil privado de
execução do mesmo aplicativo Rails, restrito
às operações de provisionamento.

Não introduzir microsserviços independentes,
filas contendo chaves ou dependências externas
de gerenciamento de segredos.

O processo privado de provisionamento deverá:

- Receber diretamente a operação autorizada.
- Validar a sessão e a prova administrativa.
- Ler os parâmetros históricos necessários.
- Utilizar os arquivos de segredo autorizados.
- Encapsular a chave.
- Persistir o registro protegido.
- Registrar a auditoria correspondente.

Definir um papel PostgreSQL operacional específico
para a custódia criptográfica, caso os papéis
existentes não ofereçam isolamento suficiente.

Não reaproveitar indiscriminadamente
capsule_provision, atualmente destinado ao
provisionamento de identidades administrativas.

Garantir acesso mínimo aos registros de:

- Sessões e autorização administrativa.
- Provas sensíveis.
- Parâmetros históricos.
- Custódia criptográfica.
- Auditoria.

Não conceder acesso amplo aos usuários,
depósitos, pagamentos ou storages.

O papel capsule_migrate continuará sendo
a autoridade estrutural.

A API pública e os workers genéricos não terão
acesso à tabela de chaves operacionais.

O papel administrativo rotineiro poderá
consultar exclusivamente o estado da custódia,
por projeção ou view restrita.

Não conceder SELECT sobre wrapped_key ou
key_identity para permitir consultas de status.

O futuro worker criptográfico receberá suas
permissões somente no requisito correspondente.

Validar os privilégios utilizando conexões
autenticadas com os papéis reais do PostgreSQL.

## 19. Fluxo transacional

O provisionamento deverá:

1. Validar autenticação e autorização.
2. Validar a estrutura da solicitação.
3. Localizar a cápsula.
4. Obter os parâmetros imutáveis.
5. Conferir a associação histórica.
6. Validar a configuração dos segredos.
7. Bloquear a associação correspondente.
8. Verificar a existência de chave cadastrada.
9. Calcular a identidade efetiva.
10. Verificar duplicidade.
11. Encapsular a Capsule Key.
12. Verificar a recuperação interna e associação.
13. Persistir o registro protegido.
14. Registrar a auditoria.
15. Retornar somente o estado administrativo.

Não realizar operações remotas ou processamento
de mídia dentro da transação.

A operação deverá ser idempotente quando a mesma
chave for apresentada para a mesma associação
histórica, mediante nova autorização válida.

Não gerar outro registro ou substituir o ciphertext
em uma repetição idêntica.

Caso já exista uma chave efetivamente diferente,
rejeitar a solicitação.

Caso a mesma chave esteja associada a outra cápsula,
rejeitar a solicitação sem revelar qual cápsula
possui a chave.

Em concorrência:

- Garantir um único registro por associação.
- Garantir unicidade da identidade efetiva.
- Tratar violações das constraints com respostas
  seguras e consistentes.
- Não expor detalhes do índice ou valores secretos.

## 20. Consulta de estado

Implementar:

GET /api/v1/admin/capsules/:id/crypto/key/status

Retornar somente metadados administrativos
necessários para identificar a preparação
criptográfica da cápsula.

Exemplo:

{
  "capsule_uuid": "00112233-4455-4677-8899-aabbccddeeff",
  "status": "provisioned_unconfirmed",
  "crypto_version": 1,
  "key_generation": 1,
  "provisioned_at": "2026-12-14T12:00:00Z"
}

Estados mínimos:

- not_provisioned
- provisioned_unconfirmed

Se não existirem parâmetros do RF019, utilizar
o tratamento de conflito previsto no contrato.

Não declarar uma chave confirmada apenas pela
existência do registro no PostgreSQL.

Não retornar:

- Capsule Key.
- Wrapped key.
- Identidade HMAC.
- KEK.
- Segredo de identidade.
- Caminhos de arquivos secretos.
- Informações internas de memória.

Não implementar endpoint de consulta,
exportação ou visualização da chave.

## 21. Respostas HTTP

Seguir o padrão existente de erros.

- 201: provisionamento inicial concluído.
- 200: repetição idempotente ou consulta de estado.
- 400: JSON malformado ou inválido.
- 401: sessão administrativa ausente ou inválida.
- 403: ausência de permissão ou confirmação exigida.
- 404: cápsula inexistente.
- 409: parâmetros ausentes, associação divergente,
  chave diferente já cadastrada ou duplicidade.
- 413: corpo acima do limite autorizado.
- 422: violação semântica do formato, quando
  previsto pelo padrão existente.
- 503: indisponibilidade criptográfica,
  configuração inválida ou falha operacional.

Manter consistência com os contratos RF010 e RF019.

Não revelar qual outra cápsula contém uma
chave duplicada.

Não retornar detalhes de OpenSSL ou PostgreSQL.

Aplicar Cache-Control: no-store a todas as respostas
deste domínio.

## 22. Proteção contra exposição de segredos

Revisar todos os caminhos relevantes de execução:

- Logs Rails.
- Logs Puma.
- Logs de proxy.
- Logs SQL.
- Parâmetros de requisição.
- Auditoria.
- Tratamento de exceções.
- Representação de objetos Ruby.
- Ferramentas de diagnóstico.
- Relatórios de testes.

Filtrar capsule_key, wrapped_key, key_identity,
KEK e segredos equivalentes.

Não registrar o corpo integral da requisição.

Não registrar valores secretos em mensagens
de validação.

Não inserir a chave em:

- Jobs Solid Queue.
- Argumentos de jobs.
- URLs.
- Query strings.
- Cookies.
- Sessões.
- Cache.
- Arquivos temporários da API.
- Eventos de auditoria.

Processar o material exclusivamente no caminho
síncrono autorizado de provisionamento.

Reduzir a permanência de referências ao material
secreto em memória tanto quanto possível.

Não prometer apagamento seguro integral da
memória de processos Ruby.

## 23. Auditoria

Registrar eventos de:

- Provisionamento concluído.
- Tentativa de provisionamento rejeitada.
- Repetição idempotente, conforme política existente.
- Conflito de associação.
- Falha operacional relevante.
- Falha de configuração dos segredos.

Registrar somente:

- Identidade administrativa.
- UUID da cápsula.
- Tipo da operação.
- Resultado.
- Instante.
- Identificador de correlação.
- Identificador da KEK, quando aplicável.

Não registrar:

- MASTER.
- Capsule Key.
- Wrapped key.
- KEK.
- Segredo de identidade.
- Identidade HMAC.
- Corpo integral da requisição.
- Dados sensíveis da reautenticação.

Não transformar logs de falhas em um mecanismo
de verificação pública de chaves candidatas.

## 24. Backup e recuperação

Documentar a preparação e recuperação dos segredos.

A documentação deverá distinguir:

1. Backup físico offline da MASTER.
2. Backup offline protegido da KEK.
3. Backup offline protegido do segredo de identidade.
4. Backup convencional do PostgreSQL.
5. Backup dos parâmetros históricos.

Nunca armazenar os segredos de custódia junto
ao backup convencional do banco.

A recuperação utilizando a mesma KEK deverá
permitir recuperar as chaves encapsuladas
sem alterar os parâmetros históricos.

A perda definitiva da KEK poderá ser resolvida
futuramente pela reconstrução das Capsule Keys
utilizando a MASTER offline e os parâmetros
históricos preservados.

Esse procedimento exigirá confirmação independente,
reencapsulamento controlado e preservação das
identidades efetivas e do estado dos nonces.

Não implementar reconstrução automática neste RF.

A recuperação do cofre não autoriza automaticamente
novas criptografias.

A continuidade segura das reservas de nonce
será tratada pelo RF021 e pela PD-21.

Não declarar integralmente resolvidas as políticas
de localização, quantidade, retenção e sucessão
dos backups físicos.

## 25. Disponibilidade comercial

Manter a disponibilidade comercial desabilitada,
utilizando o campo efetivamente existente:

commercially_available: false

A existência de parâmetros criptográficos,
uma KEK válida ou uma Capsule Key encapsulada
não autoriza comercialização.

Não habilitar:

- Pagamentos.
- Selagem de depósitos.
- Criptografia de memórias reais.
- Descriptografia operacional de memórias.
- Abertura antecipada.
- Comercialização de cápsulas.

## 26. Testes obrigatórios

Executar testes proporcionais ao requisito,
conforme AGENTS.md.

### 26.1. AES-KWP

Validar:

- Suporte efetivo da biblioteca utilizada.
- Vetores oficiais RFC 5649 aplicáveis.
- Encapsulamento com AES-256-KWP.
- Recuperação dos bytes originais.
- KEK incorreta.
- Ciphertext adulterado.
- Ciphertext truncado.
- Associação histórica divergente.
- Troca de registros entre cápsulas.
- Formatos internos inválidos.

Utilizar referência independente para confirmar
o encapsulamento AES-256-KWP.

Não apresentar somente um round-trip realizado
pela mesma implementação como prova suficiente
de interoperabilidade.

Preservar os vetores anteriores de HKDF e AES-GCM.

Não adicionar Python como dependência de runtime.

### 26.2. Configuração dos segredos

Validar:

- Arquivos válidos.
- Arquivos ausentes.
- Comprimentos incorretos.
- Permissões incompatíveis.
- Configuração ausente.
- Ambiente incompatível.
- KEK incorreta após reinício.
- Segredo de identidade alterado.
- Ausência de geração automática.
- Preservação do material encapsulado em falhas.

### 26.3. Provisionamento

Validar:

- Cadastro inicial.
- Chave com zeros iniciais.
- Associação correta.
- Campos inválidos.
- Campos duplicados.
- Parâmetros divergentes.
- Cápsula inexistente.
- Cápsula sem parâmetros.
- Idempotência.
- Chave diferente em cápsula já provisionada.
- Chave repetida em outra cápsula.
- Concorrência.
- Rollback em falha de encapsulamento.
- Rollback em falha de persistência.
- Ausência de confirmação criptográfica indevida.

### 26.4. Segurança administrativa

Validar:

- Sessão ausente.
- MFA incompleto.
- Permissão ausente.
- Prova sensível ausente.
- Prova expirada.
- Prova destinada a outra operação.
- Prova destinada a outra cápsula.
- Reutilização da prova.
- Origem inválida.
- CSRF inválido.
- Limite de corpo HTTP.
- Ausência de rotas na API pública.

### 26.5. Segurança do PostgreSQL

Validar utilizando os papéis reais:

- Permissões necessárias ao provisionamento.
- Ausência de acesso pela API pública.
- Ausência de acesso pelos workers genéricos.
- Consulta administrativa restrita ao estado.
- Ausência de acesso aos valores encapsulados
  pela administração rotineira.
- Imutabilidade.
- Exclusão restritiva.
- Rejeição de TRUNCATE.
- Constraints de unicidade.
- Rollback destrutivo recusado.

### 26.6. Exposição de material criptográfico

Utilizar uma Capsule Key sintética identificável
para verificar a ausência de material secreto em:

- Respostas HTTP.
- Logs.
- Auditorias.
- Sessões.
- Jobs.
- Arquivos temporários.
- Registros não autorizados do banco.
- Mensagens de exceção.

Não imprimir a chave sintética desnecessariamente
no relatório final.

### 26.7. Recuperação controlada

Realizar um teste direcionado contendo:

1. Provisionamento de uma Capsule Key sintética.
2. Persistência do registro encapsulado.
3. Reinício do processo autorizado.
4. Disponibilização da mesma KEK.
5. Recuperação interna dos mesmos 32 bytes.
6. Validação dos parâmetros históricos.
7. Tentativa com KEK incorreta.
8. Confirmação da falha segura.
9. Restauração da KEK correta.
10. Confirmação da recuperação.

Esse ensaio não constitui homologação completa
do Disaster Recovery Kit.

### 26.8. Jornada administrativa integrada

Executar em DEV:

1. Criar uma cápsula sintética.
2. Exportar os parâmetros RF019.
3. Derivar a Capsule Key externamente com
   material exclusivamente sintético.
4. Autenticar administrador com MFA.
5. Obter confirmação sensível.
6. Provisionar a chave.
7. Consultar o estado administrativo.
8. Confirmar provisioned_unconfirmed.
9. Confirmar ausência de chave nas respostas.
10. Repetir o provisionamento autorizado.
11. Tentar associar a mesma chave a outra cápsula.
12. Confirmar rejeição segura.
13. Verificar o material encapsulado no PostgreSQL.
14. Confirmar a indisponibilidade comercial.

Utilizar o ambiente Docker existente quando
disponível.

Não declarar uma execução em containers quando
os ensaios tiverem ocorrido apenas em ambiente
nativo.

### 26.9. Qualidade

Ao concluir:

- Executar testes direcionados.
- Executar a regressão padrão do projeto.
- Executar RuboCop.
- Executar Brakeman.
- Validar o OpenAPI administrativo.
- Confirmar preservação do OpenAPI público.

Não repetir suítes especializadas de armazenamento
ou mídia sem impacto identificado.

Evitar reconstruções desnecessárias das ferramentas
de vídeo e dos ambientes existentes.

## 27. Auditoria abrangente futura

Registrar uma pendência técnica para auditoria
integrada de todas as funcionalidades do projeto.

Utilizar o próximo identificador RT disponível,
sem sobrescrever registros existentes.

A auditoria deverá ser realizada em marco próprio
de homologação e incluir:

- Autenticação e recuperação de contas.
- Autorização e segregação administrativa.
- Permissões PostgreSQL.
- Regras de negócio.
- Cadastro e publicação de cápsulas.
- Depósitos e processamento de vídeos.
- Custódia de chaves.
- Nonces e orçamento criptográfico.
- Criptografia e descriptografia.
- Integridade e replicação.
- Pagamentos.
- Abertura e disponibilização de memórias.
- Backup e recuperação de desastre.
- Concorrência e falhas operacionais.
- Privacidade e exposição de segredos.

Reaproveitar o plano de homologação existente.

Não implementar ou executar essa auditoria
abrangente neste RF.

Manter obrigatórios os testes específicos
da alteração atual.

## 28. Fora do escopo

Não implementar:

- Alterações no Capsule Key Manager.
- Interface gráfica administrativa.
- Geração ou derivação da MASTER.
- Derivação operacional das Capsule Keys.
- Chaves individuais por vídeo.
- Rotação automática das Capsule Keys.
- Rotação operacional da KEK.
- Rotação do segredo de identidade.
- Reconstrução automática do cofre.
- Confirmação de origem por mecanismo não aprovado.
- Gerenciamento de nonces.
- Autoridade de reservas.
- Orçamento criptográfico acumulado.
- Criptografia de vídeos ou mensagens.
- Replicação criptografada.
- Descriptografia operacional.
- OpenBao.
- KMS externo.
- HSM.
- Novo sistema de filas.
- Auditoria abrangente da aplicação.
- Infraestrutura de produção.

## 29. Documentação

Atualizar os documentos efetivamente afetados:

- Documentação do banco de dados.
- OpenAPI administrativo.
- Permissões e papéis PostgreSQL.
- CAPSULE_KEY_CUSTODY.md.
- CAPSULE_API_INTEGRATION.md.
- SECURITY.md.
- Procedimentos de configuração DEV.
- Histórico de decisões arquiteturais.
- Registro de pendências técnicas.
- Changelog.
- Versão da aplicação.

Documentar o formato interno KWP v1 e o formato
secreto de provisionamento em referências próprias
ou nas seções existentes apropriadas.

Adicionar os vetores de encapsulamento necessários
sem modificar os vetores anteriores.

Registrar expressamente:

- A KEK é independente da MASTER.
- O segredo de identidade é independente da KEK.
- A Capsule Key permanece única por cápsula.
- O Key Manager permanece offline.
- O Key Manager não gerencia nonces operacionais.
- A confirmação inicial permanece pendente.
- O modelo não protege contra comprometimento
  integral do processo criptográfico autorizado.
- A homologação de produção permanece pendente.

Não declarar PD-08, PD-09 ou PD-21 integralmente
resolvidas.

## 30. Critérios de aceitação

O RF020 será considerado concluído em DEV quando:

- A KEK puder ser gerada e instalada com segurança.
- Os segredos forem independentes e protegidos.
- A administração autorizada puder provisionar
  uma Capsule Key.
- A chave estiver encapsulada com AES-256-KWP.
- A associação histórica estiver protegida.
- O PostgreSQL armazenar somente material protegido.
- A identidade efetiva impedir duplicidade.
- Registros persistidos estiverem protegidos.
- A mesma chave puder ser recuperada internamente
  com a KEK correta.
- A KEK incorreta produzir falha segura.
- As permissões estiverem segregadas.
- Não existir endpoint de exposição da chave.
- Os logs não contiverem material secreto.
- A confirmação criptográfica permanecer pendente.
- A disponibilidade comercial permanecer desabilitada.
- Os testes aplicáveis estiverem aprovados.
- A documentação estiver atualizada.

Não considerar a custódia homologada para produção
apenas pela conclusão deste requisito.

## 31. Relatório final

Apresentar:

- Resumo da implementação.
- Arquivos criados e modificados.
- Migration e estrutura do banco.
- Formato interno de encapsulamento.
- Algoritmo e biblioteca efetivamente utilizados.
- Evidências dos vetores AES-KWP.
- Procedimento de geração e instalação dos segredos.
- Modelo de segregação de processos.
- Permissões PostgreSQL efetivas.
- Endpoints implementados.
- Estado administrativo resultante.
- Testes de duplicidade e concorrência.
- Evidências da recuperação controlada.
- Evidências da ausência de segredos nos logs.
- Resultado da jornada administrativa.
- Resultado dos testes e ferramentas de qualidade.
- Pendência de confirmação inicial.
- Registro da auditoria abrangente futura.
- Pendências e riscos identificados.
- Documentação atualizada.
- Versão final da aplicação.
- Versão final do OpenAPI administrativo.

Distinguir verificações realizadas, funcionalidades
implementadas e homologações ainda pendentes.

Não implementar requisitos posteriores.