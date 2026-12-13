# RF003 — Abstração e integração Storage S3

## 1. Identificação

- Projeto: Capsule API
- Repositório: capsule-api
- Requisito: RF003
- Título: Abstração e integração Storage S3
- Dependências: RF001 e RF002
- Versão de referência: 0.3.0
- Ambiente de implementação e validação: DEV

## 2. Objetivo

Implementar a camada fundamental de armazenamento
de objetos da Capsule API utilizando Ruby e a
interface compatível com S3.

A camada deverá permitir comunicação independente
com os storages primário e secundário.

A aplicação deverá permanecer desacoplada dos
fornecedores concretos de armazenamento.

A solução deverá fornecer operações reutilizáveis,
testáveis e seguras para os requisitos futuros
de mídia, criptografia, redundância e preservação.

Não implementar regras comerciais neste requisito.

## 3. Documentação de referência

Consultar as seções pertinentes dos seguintes arquivos:

- AGENTS.md.
- README.md.
- docs/project/PROJECT_SPECIFICATION.md.
- docs/project/ARCHITECTURE.md.
- docs/project/BUSINESS_RULES.md.
- docs/project/SECURITY.md.
- docs/project/PENDING_DECISIONS.md.
- docs/architecture/SCALABILITY.md.
- docs/architecture/STORAGE_ARCHITECTURE.md.
- docs/operations/STORAGE_DEV.md.
- docs/adr/ADR-002-seaweedfs-dev.md.
- docs/rf/RF001.md.
- docs/rf/RF002.md.
- docs/crypto/ENCRYPTION_FORMAT.md.
- docs/crypto/CRYPTO_VALIDATION.md.

Os documentos criptográficos deverão ser consultados
somente para compreender os requisitos de integridade
e preservação dos bytes dos futuros objetos cifrados.

Não implementar algoritmos criptográficos neste RF,
exceto o cálculo de SHA-256 para integridade.

Não resolver unilateralmente decisões pendentes.

Utilizar as skills existentes somente quando
suas responsabilidades forem afetadas.

## 4. Preservação das entregas anteriores

Antes de implementar, analisar a infraestrutura
e o código existentes.

Preservar:

- Rails API Only.
- PostgreSQL.
- Puma.
- Solid Queue.
- Separação entre API e worker.
- Escalabilidade horizontal.
- Isolamento dos ambientes.
- Migrações controladas.
- Health checks existentes.
- SeaweedFS 4.57 no ambiente DEV.
- Independência dos dois storages.
- Credenciais independentes.
- Redes privadas.
- Volumes persistentes.
- Separação dos arquivos Compose.
- Testes de infraestrutura do RF002.
- Testes criptográficos herdados do Key Manager.

Não atualizar dependências existentes sem necessidade
diretamente relacionada a este requisito.

## 5. Dependência S3

Adicionar ao Gemfile:

    aws-sdk-s3

Selecionar uma versão estável, suportada e compatível
com as versões existentes de Ruby e Rails.

Consultar a documentação oficial da versão selecionada.

Referência:

    https://docs.aws.amazon.com/sdk-for-ruby/v3/api/

Atualizar o Gemfile.lock.

Registrar:

- Versão selecionada.
- Dependências transitivas adicionadas.
- Compatibilidade com SeaweedFS.
- Configurações específicas necessárias.
- Limitações identificadas.

Não adicionar SDKs específicos de outros fornecedores.

Não instalar a gem aws-sdk completa quando
aws-sdk-s3 for suficiente.

Não utilizar Active Storage neste requisito.

## 6. Princípios arquiteturais

A camada de armazenamento deverá respeitar:

- Separação de responsabilidades.
- Independência de fornecedor.
- Configuração externalizada.
- Segurança por padrão.
- Testabilidade.
- Escalabilidade horizontal.
- Tratamento explícito de falhas.
- Baixo acoplamento.
- Simplicidade.

As futuras regras de negócio não deverão depender
diretamente de Aws::S3::Client.

Tipos de respostas e exceções específicas do SDK
deverão permanecer encapsulados na integração S3.

Não criar frameworks internos de armazenamento.

Não implementar abstrações para tecnologias que
ainda não possuem necessidade concreta.

## 7. Estrutura da camada de armazenamento

Organizar a implementação respeitando as convenções
do Ruby on Rails e o autoloading do Zeitwerk.

Estrutura de referência:

    app/services/storage/
        configuration.rb
        client_factory.rb
        registry.rb
        service.rb
        s3_adapter.rb
        integrity.rb
        errors.rb
        results/

Responsabilidades:

### Configuration

Representar e validar a configuração de cada storage.

### ClientFactory

Construir clientes S3 com configurações independentes.

### Registry

Disponibilizar os storages configurados por
identificadores internos explícitos.

### Service

Fornecer a interface estável utilizada pelos
demais módulos da aplicação.

### S3Adapter

Encapsular as operações específicas do AWS SDK S3.

### Integrity

Calcular e verificar SHA-256 dos objetos.

### Errors

Representar erros conhecidos da camada de armazenamento.

### Results

Representar resultados independentes do fornecedor,
quando necessário.

A estrutura é uma referência de responsabilidades.

O Codex poderá simplificar a quantidade de arquivos
quando isso não comprometer o desacoplamento,
a clareza e a testabilidade.

Não criar classes vazias para antecipar
funcionalidades futuras.

Não utilizar padrões de projeto desnecessários.

## 8. Configuração dos storages

Preparar duas configurações independentes:

- primary.
- secondary.

Cada configuração deverá possuir, quando aplicável:

- Identificador lógico.
- Endpoint.
- Região.
- Bucket.
- Credencial de acesso.
- Configuração de endereçamento path-style.
- Timeout de conexão.
- Timeout de leitura.
- Política de retries.
- Configuração de TLS.

As configurações deverão ser validadas antes
da utilização do respectivo storage.

Não realizar chamadas externas apenas ao carregar
a aplicação Rails.

Não impedir a inicialização da API devido à ausência
ou indisponibilidade dos storages.

Operações que dependam de storage deverão falhar
explicitamente quando sua configuração estiver
ausente ou inválida.

Não utilizar o storage primário como fallback
implícito para uma configuração secundária ausente.

Não criar configurações compartilhadas que permitam
misturar credenciais entre os dois storages.

## 9. Variáveis de ambiente

Preservar as variáveis estabelecidas pelo RF002.

Complementar, quando necessário:

    STORAGE_PRIMARY_ENDPOINT
    STORAGE_PRIMARY_REGION
    STORAGE_PRIMARY_BUCKET
    STORAGE_PRIMARY_ACCESS_KEY_ID
    STORAGE_PRIMARY_SECRET_ACCESS_KEY
    STORAGE_PRIMARY_FORCE_PATH_STYLE

    STORAGE_SECONDARY_ENDPOINT
    STORAGE_SECONDARY_REGION
    STORAGE_SECONDARY_BUCKET
    STORAGE_SECONDARY_ACCESS_KEY_ID
    STORAGE_SECONDARY_SECRET_ACCESS_KEY
    STORAGE_SECONDARY_FORCE_PATH_STYLE

    STORAGE_CONNECT_TIMEOUT
    STORAGE_READ_TIMEOUT
    STORAGE_MAX_ATTEMPTS

Os nomes são referências e deverão ser compatibilizados
com as configurações efetivamente existentes.

Permitir configuração independente por storage
quando existir necessidade técnica.

Não introduzir variáveis duplicadas com
responsabilidades equivalentes.

### 9.1 Ambiente DEV

Utilizar os endpoints internos existentes:

    http://storage-primary:8333
    http://storage-secondary:8333

Utilizar autenticação SigV4 e endereçamento path-style,
conforme validado no RF002.

Utilizar exclusivamente credenciais DEV.

Não publicar os endpoints dos storages no host.

### 9.2 Ambiente de testes

Utilizar clientes simulados para testes unitários.

Para testes reais de integração, utilizar a infraestrutura
SeaweedFS isolada e dados sintéticos.

Não utilizar credenciais de produção.

Não permitir que testes automatizados utilizem
acidentalmente buckets reais.

### 9.3 Ambientes futuros

Preparar a camada para receber endpoints e
configurações diferentes.

Não provisionar STAGING ou PROD neste requisito.

Não definir fornecedores de produção.

Não tornar o uso de path-style obrigatório
para todos os futuros fornecedores.

### 9.4 Segurança das configurações

Atualizar o .env.example.

Não registrar segredos em:

- Logs.
- Exceções.
- Relatórios.
- Resultados de testes.
- Código-fonte.
- Fixtures.
- Documentação.
- Contratos OpenAPI.

Não introduzir a MASTER ou Capsule Keys.

## 10. Factory de clientes S3

Implementar um mecanismo centralizado para
construção de clientes S3.

Garantir que:

- Cada storage utilize sua própria configuração.
- Cada storage utilize suas próprias credenciais.
- Os endpoints sejam independentes.
- A configuração de região seja respeitada.
- A configuração path-style seja respeitada.
- Os timeouts sejam configuráveis.
- Os retries sejam limitados.
- O cliente possa ser substituído em testes.

Evitar alterações globais em Aws.config que possam
misturar configurações dos storages.

Não depender de credenciais AWS existentes
na máquina do desenvolvedor.

Em DEV e nos testes reais de integração, utilizar
explicitamente as credenciais locais configuradas.

Não permitir fallback silencioso para credenciais
de instâncias EC2 ou outros provedores externos.

A política de credenciais de produção será
definida posteriormente.

Não compartilhar conexões abertas antes de fork
de processos Puma sem verificar a segurança
do ciclo de vida do SDK.

Se clientes forem reutilizados, garantir que
o mecanismo seja seguro para threads e processos.

Não armazenar estado de negócio em clientes S3.

## 11. Registro dos storages

Disponibilizar um mecanismo interno para
seleção explícita do storage.

Interface conceitual:

    Storage::Registry.fetch(:primary)
    Storage::Registry.fetch(:secondary)

Os identificadores internos inicialmente
reconhecidos serão:

- primary.
- secondary.

Identificadores desconhecidos deverão gerar
erro explícito de configuração.

Não permitir que parâmetros arbitrários de
requisições HTTP determinem:

- Endpoints.
- Credenciais.
- Identidades de storage.
- Buckets externos.
- Configurações de rede.

Não implementar seleção automática de fornecedor.

Não implementar balanceamento entre storages.

Não implementar failover automático.

## 12. Buckets

Utilizar buckets privados de desenvolvimento.

Nome de referência:

    capsule-dev-objects

Manter separado o bucket de infraestrutura
utilizado pelos testes do RF002.

O bucket comercial definitivo ainda não está definido.

Não aprovar neste requisito a estrutura final
de buckets temporários, selados ou liberados.

Disponibilizar um procedimento explícito e
idempotente de preparação dos buckets DEV.

O procedimento deverá:

- Validar as configurações.
- Utilizar somente endpoints DEV autorizados.
- Criar o bucket quando estiver ausente.
- Preservar objetos existentes.
- Não alterar políticas inesperadamente.
- Não apagar buckets.
- Não apagar volumes.

Não criar buckets automaticamente durante o boot
da aplicação ou inicialização de workers.

Não conceder implicitamente permissões
administrativas à futura identidade operacional
de produção.

## 13. Contrato da interface Storage Service

Implementar uma interface interna consistente
para as operações fundamentais.

Operações previstas:

    put_object
    get_object
    head_object
    object_exists?
    verify_integrity
    check_connection

O contrato deverá definir explicitamente:

- Parâmetros aceitos.
- Tipos de entrada.
- Resultados.
- Tratamento de erros.
- Limites de tamanho.
- Responsabilidade pelo fechamento de streams.
- Comportamento em caso de falha.
- Comportamento de retries.

A interface não deverá expor diretamente
respostas específicas do AWS SDK.

Não criar endpoints HTTP para essas operações.

Não permitir acesso direto dos futuros frontends
aos clientes internos de armazenamento.

## 14. Identificação dos objetos

Os objetos serão identificados por uma object key.

A object key deverá ser:

- Explícita.
- Validada.
- Não vazia.
- Compatível com S3.
- Independente do nome original de arquivos.
- Independente de caminhos do sistema operacional.

Definir e documentar limites técnicos apropriados
para as object keys, respeitando a codificação
aceita pelo SDK e pelo fornecedor DEV.

Não utilizar:

- E-mail.
- Nome de usuário.
- CPF.
- Telefone.
- Título de memória.
- Informações pessoais.

Não construir caminhos locais diretamente a
partir de object keys.

Não utilizar object keys como nomes de arquivos
temporários sem tratamento seguro.

Não estabelecer ainda a estrutura definitiva
de identificação comercial dos objetos.

Utilizar identificadores sintéticos únicos
nos testes.

## 15. Gravação de objetos

Implementar:

    put_object

A operação deverá aceitar os bytes do objeto
ou uma fonte de leitura compatível com streaming.

Parâmetros conceituais:

- Object key.
- Conteúdo binário ou IO.
- Content-Type.
- Tamanho esperado, quando aplicável.

A operação deverá permitir armazenamento
de conteúdo binário sem transformação.

Garantir que:

- Os bytes não sejam modificados.
- O encoding não altere o conteúdo.
- O conteúdo não seja convertido para Base64.
- O conteúdo não seja comprimido implicitamente.
- O objeto não seja criptografado implicitamente.
- Os bytes não sejam registrados em logs.

O resultado deverá fornecer informações suficientes
para identificar o objeto armazenado e seu tamanho.

Quando disponíveis, identificadores técnicos
do fornecedor poderão ser retornados como
metadados opcionais.

O ETag não deverá ser considerado um SHA-256.

Não retornar sucesso quando a gravação falhar.

### 15.1 Sobrescrita

A operação deverá declarar explicitamente
se existe possibilidade de substituir uma
object key já existente.

Não utilizar HeadObject seguido de PutObject
como garantia atômica contra sobrescrita.

Não assumir suporte a gravações condicionais
sem validação real no SeaweedFS selecionado.

Utilizar object keys exclusivas nos testes.

O requisito definitivo de proteção contra
sobrescrita de conteúdo selado será implementado
posteriormente.

Não disponibilizar esta camada como interface
de escrita de memórias já seladas.

### 15.2 Resultado incerto

Uma falha de rede ou timeout pode ocorrer
depois que o fornecedor recebeu o objeto.

Nessas situações:

- Não afirmar automaticamente que o objeto
  não foi armazenado.
- Representar a incerteza do resultado.
- Não iniciar compensação destrutiva.
- Não apagar objetos automaticamente.
- Não realizar novas tentativas ilimitadas.

Documentar que reconciliação comercial e
idempotência persistente serão requisitos futuros.

## 16. Leitura de objetos

Implementar:

    get_object

A operação deverá recuperar os bytes associados
à object key solicitada.

Priorizar uma interface compatível com
streaming ou utilização de IO.

Não carregar arquivos integralmente em memória
por conveniência quando isso for desnecessário.

Garantir:

- Preservação dos bytes originais.
- Tratamento de erros de comunicação.
- Tratamento de objeto inexistente.
- Controle do tamanho recuperado.
- Liberação adequada dos recursos.
- Ausência de conteúdo em logs.

Definir e documentar limites técnicos para
operações em memória.

Caso um destino temporário seja utilizado:

- Utilizar mecanismo seguro de arquivos temporários.
- Não utilizar object key como caminho local.
- Limitar o tamanho permitido.
- Remover recursos temporários após uso ou falha.
- Não expor os arquivos publicamente.

Não retornar URLs públicas.

Não gerar URLs pré-assinadas.

Não implementar reprodução de vídeos.

Não implementar downloads comerciais.

Esta operação é interna e não substitui
autorização ou autenticação criptográfica.

## 17. Consulta de metadados

Implementar:

    head_object

Retornar somente metadados necessários
à camada de armazenamento.

Exemplos:

- Object key.
- Tamanho em bytes.
- Content-Type.
- ETag, quando fornecido.
- Data de modificação, quando fornecida.
- Version ID, quando disponível.

Não assumir que todos os fornecedores
oferecerão os mesmos metadados.

Tratar informações opcionais explicitamente.

Não utilizar metadados do próprio objeto como
fonte independente de integridade.

Não utilizar metadados S3 para armazenar
informações pessoais ou segredos.

## 18. Verificação de existência

Implementar:

    object_exists?

A operação deverá distinguir:

- Objeto confirmado como existente.
- Objeto confirmado como inexistente.
- Impossibilidade de verificar sua existência.

Retornar false somente quando a inexistência
do objeto puder ser confirmada.

Não retornar false para:

- Credenciais inválidas.
- Acesso negado.
- Timeout.
- Falha de DNS.
- Falha de conexão.
- Indisponibilidade do fornecedor.
- Configuração inválida.
- Bucket inexistente ou não verificável.

Considerar que alguns fornecedores podem
retornar HTTP 403 para objetos inexistentes,
dependendo das permissões configuradas.

Não interpretar genericamente HTTP 403
como confirmação de inexistência.

## 19. Verificação de integridade

Implementar:

    verify_integrity

Utilizar SHA-256 para verificação dos bytes.

Utilizar a biblioteca padrão do Ruby
ou OpenSSL quando apropriado.

Não implementar algoritmos de hash próprios.

### 19.1 Contrato de integridade

A verificação deverá receber:

- Storage selecionado.
- Object key.
- SHA-256 esperado.
- Tamanho esperado, quando disponível.

O SHA-256 esperado deverá ser fornecido
pelo chamador por meio de uma referência
independente do objeto recuperado.

A representação textual do digest deverá
utilizar 64 caracteres hexadecimais minúsculos.

Validar a estrutura do digest antes de executar
a operação.

Não aceitar valores incompletos ou malformados.

### 19.2 Processamento

Calcular SHA-256 sobre todos os bytes
do objeto recuperado.

Preferir cálculo incremental por blocos.

Não modificar o conteúdo durante o cálculo.

Não utilizar:

- ETag.
- Nome do objeto.
- Tamanho isoladamente.
- Data de modificação.
- Checksum fornecido exclusivamente pelo
  mesmo objeto.

### 19.3 Resultado

O resultado deverá distinguir:

- Objeto íntegro.
- Digest divergente.
- Tamanho divergente.
- Objeto inexistente.
- Falha de acesso.
- Falha de comunicação.
- Configuração inválida.

Uma falha de acesso não comprova corrupção.

Um objeto indisponível não deve ser
classificado automaticamente como corrompido.

Não retornar sucesso quando a verificação
não puder ser concluída.

Não realizar reparação automática.

### 19.4 Compatibilidade criptográfica futura

Os futuros objetos criptografados deverão ser
armazenados e recuperados sem alteração de bytes.

O SHA-256 deverá poder abranger integralmente
o envelope criptográfico v1.

O digest não substitui a autenticação AES-GCM.

Não implementar:

- AES-GCM.
- HKDF.
- AAD.
- Nonces.
- Derivação de chaves.
- Autenticação criptográfica do envelope.

Essas funcionalidades pertencem a requisitos
específicos posteriores.

## 20. Verificação de conectividade

Implementar:

    check_connection

A operação deverá verificar a capacidade
de acessar o bucket configurado utilizando
as credenciais do respectivo storage.

Utilizar uma operação não destrutiva,
preferencialmente HeadBucket, quando compatível.

Distinguir:

- Storage acessível.
- Storage inacessível.
- Credenciais rejeitadas.
- Acesso negado.
- Bucket indisponível ou inexistente.
- Configuração inválida.

Quando a resposta do fornecedor não permitir
distinguir a causa, representar a incerteza
em vez de inventar uma classificação.

A verificação deverá possuir timeout limitado.

Não utilizar gravações recorrentes para
verificar conectividade.

Documentar que a conectividade autenticada
não comprova, isoladamente, capacidade
de gravação ou integridade dos objetos.

Não criar endpoints administrativos neste RF.

## 21. Tratamento de erros

Definir erros próprios da camada de armazenamento.

Categorias de referência:

- ConfigurationError.
- InvalidInputError.
- AuthenticationError.
- AccessDeniedError.
- ObjectNotFoundError.
- BucketUnavailableError.
- ConnectionError.
- TimeoutError.
- StorageUnavailableError.
- IntegrityError.
- OperationOutcomeUnknownError.
- UnexpectedStorageError.

A nomenclatura poderá ser simplificada
conforme a implementação.

Garantir que:

- As exceções específicas do SDK não se espalhem
  pelos futuros módulos de negócio.
- As causas sejam classificadas quando possível.
- Erros desconhecidos não sejam descartados.
- Falhas não sejam convertidas em sucesso.
- Objetos inexistentes não sejam confundidos
  com indisponibilidade.
- Resultados de operações incertas sejam explícitos.

Não expor nas mensagens de erro:

- Credenciais.
- Tokens.
- Cabeçalhos de autenticação.
- URLs contendo assinaturas.
- Conteúdo de objetos.
- Informações pessoais.
- Dados criptográficos confidenciais.

Não capturar indiscriminadamente todas as
exceções para retornar nil ou false.

Preservar informações técnicas suficientes
para diagnóstico seguro.

## 22. Timeouts e retries

Configurar timeouts explícitos para
comunicação com os storages.

Valores iniciais de referência para DEV:

- Timeout de conexão: 3 segundos.
- Timeout de leitura: 30 segundos.
- Máximo de tentativas: 3, incluindo a inicial.

Os valores deverão ser externalizados
e documentados.

Ajustar os valores caso existam limitações
comprovadas na infraestrutura de teste.

Não apresentar esses valores como política
definitiva de produção.

### 22.1 Política de retries

Permitir retries limitados para falhas
transitórias compatíveis com a operação.

Não repetir automaticamente:

- Credenciais inválidas.
- Acesso negado.
- Configuração inválida.
- Erros permanentes de validação.
- Falhas de integridade.

Leituras e consultas de metadados poderão
utilizar retries limitados.

Gravações deverão possuir política específica.

Somente permitir repetição de uma gravação
quando for possível garantir a reutilização
da mesma object key e dos mesmos bytes,
sem criar efeitos incompatíveis com o
contrato de escrita.

Quando isso não puder ser garantido,
retornar resultado incerto.

Não utilizar retries simultâneos no SDK
e na camada de serviço sem controlar
o total efetivo de tentativas.

### 22.2 Streaming

Caso uma operação seja repetida:

- Garantir que a fonte de entrada seja
  reposicionável ou possa ser reproduzida.
- Não continuar a partir de uma posição incorreta.
- Não concatenar respostas parciais.
- Não aceitar downloads incompletos como válidos.

Documentar a diferença entre timeout de
leitura do SDK e prazo total da operação.

Não implementar mecanismos complexos de
circuit breaker neste requisito.

## 23. Compatibilidade com SeaweedFS

Considerar os resultados do RF002.

O ambiente DEV já validou:

- SigV4.
- Endereçamento path-style.
- Autenticação independente.
- PutObject.
- GetObject.
- HeadObject.
- HeadBucket.
- Integridade explícita por SHA-256.

Analisar a compatibilidade do AWS SDK Ruby
com SeaweedFS 4.57.

Validar especialmente:

- Cálculo automático de checksums.
- Validação automática de checksums.
- Transferência de conteúdo binário.
- Utilização de streams.
- Cabeçalhos gerados pelo SDK.
- Tratamento de respostas HTTP.
- Comportamento dos retries.

Se forem necessários ajustes nos checksums
automáticos do SDK para compatibilidade,
aplicá-los de forma explícita e documentada.

Não desabilitar verificações de segurança
globalmente apenas para eliminar erros.

Preservar a verificação independente por SHA-256.

Não desabilitar validação de certificados TLS
como solução de compatibilidade.

Não assumir que o comportamento do SeaweedFS
é idêntico ao de todos os fornecedores S3.

## 24. Segurança de transporte

Permitir HTTP somente nas configurações
locais de desenvolvimento e testes autorizados.

Em ambientes futuros não locais, exigir HTTPS
com validação de certificados.

Não permitir fallback automático de HTTPS
para HTTP.

Não permitir endpoints arbitrários fornecidos
por usuários da aplicação.

Os endpoints deverão ser obtidos exclusivamente
da configuração confiável da infraestrutura.

Não implementar infraestrutura TLS de produção
neste requisito.

## 25. Logging e observabilidade

Utilizar os mecanismos existentes de
logging da Capsule API.

Registrar, quando apropriado:

- Operação realizada.
- Identificador lógico do storage.
- Resultado.
- Duração da operação.
- Categoria de erro.
- Quantidade de tentativas.
- Tamanho processado em bytes.
- Request ID ou identificador técnico de correlação.

Evitar registrar object keys completas
quando não forem necessárias ao diagnóstico.

Nunca registrar:

- Conteúdo binário.
- Mensagens privadas.
- Vídeos.
- Access keys.
- Secret access keys.
- Tokens.
- Cabeçalhos Authorization.
- Dados criptográficos confidenciais.
- Dumps completos de requisições e respostas.

Não habilitar logging HTTP detalhado do SDK
contendo material de autenticação.

Não instalar plataformas externas de monitoramento.

## 26. Escalabilidade horizontal

A camada deverá funcionar em:

- Uma instância da API.
- Múltiplas instâncias da API.
- Um worker.
- Múltiplos workers.

Garantir que:

- Os storages sejam serviços compartilhados.
- Nenhum objeto dependa exclusivamente do
  sistema de arquivos de um container Rails.
- Os clientes sejam configurados independentemente
  de cada processo.
- Não exista dependência de afinidade de sessão.
- Não exista estado comercial persistente
  exclusivamente na memória de um processo.
- As operações possam ser executadas
  concorrentemente quando apropriado.
- O gerenciamento de clientes respeite
  threads e processos Puma.

Não implementar lock distribuído genérico.

Não implementar fila comercial de armazenamento.

Não implementar replicação automática entre
os dois storages.

## 27. Redundância e responsabilidades futuras

A camada deverá permitir selecionar e operar
cada storage independentemente.

Exemplo conceitual:

    primary = Storage::Registry.fetch(:primary)
    secondary = Storage::Registry.fetch(:secondary)

Uma operação no primário não deverá executar
implicitamente a mesma operação no secundário.

Não implementar:

- Escrita dupla automática.
- Failover automático.
- Reparação automática.
- Reconciliação persistente de cópias.
- Catálogo comercial de objetos.
- Estados comerciais de preservação.
- Exclusão compensatória.

Os testes poderão gravar explicitamente os
mesmos bytes nos dois storages para validar
a independência e a compatibilidade.

A futura camada de redundância utilizará
esta interface para coordenar as cópias.

## 28. Exclusão de objetos

Não disponibilizar uma operação genérica de
exclusão comercial na interface Storage Service.

Não implementar:

    Storage::Service.delete_object

A exclusão de objetos sintéticos necessária
aos testes deverá ocorrer por meio de mecanismo
restrito ao ambiente de testes e infraestrutura.

A limpeza deverá:

- Validar o ambiente.
- Validar o endpoint.
- Validar o bucket.
- Utilizar apenas chaves criadas pelo próprio teste.
- Não excluir recursos preexistentes.
- Não realizar exclusão em massa.
- Não aceitar credenciais de produção.

Não criar endpoints ou tarefas operacionais
genéricas de exclusão.

A exclusão definitiva de memórias dependerá
das regras RN-020, RN-021 e RN-022 e de
requisitos específicos posteriores.

## 29. Health checks da Capsule API

Preservar:

    GET /api/v1/health/live
    GET /api/v1/health/ready

O liveness deverá continuar independente
do PostgreSQL e dos storages.

O readiness deverá preservar a verificação
existente do PostgreSQL.

A indisponibilidade de um ou dos dois
storages não deverá indisponibilizar
globalmente a API neste requisito.

Operações específicas de armazenamento
deverão informar suas próprias falhas.

Não adicionar verificações S3 recorrentes
aos health checks globais.

O monitoramento detalhado será implementado
em requisito futuro.

## 30. Testes unitários

Implementar testes RSpec para as novas
responsabilidades da camada de armazenamento.

Utilizar injeção de dependências e os
mecanismos de simulação do AWS SDK.

Não exigir SeaweedFS para executar
os testes unitários.

Os testes unitários deverão funcionar
com a composição base do RF001.

Cobrir obrigatoriamente:

### Configuração

- Configuração válida.
- Configuração ausente.
- Endpoint inválido.
- Bucket inválido.
- Timeout inválido.
- Política de retries inválida.
- Seleção de primary.
- Seleção de secondary.
- Identificador desconhecido.
- Separação das credenciais.
- Proteção dos segredos em mensagens de erro.

### Clientes

- Criação de clientes independentes.
- Configuração de endpoint.
- Configuração de região.
- Configuração path-style.
- Configuração de timeouts.
- Configuração de retries.
- Ausência de fallback indevido de credenciais.

### Gravação

- Gravação bem-sucedida.
- Preservação de bytes binários.
- Entrada inválida.
- Falha de acesso.
- Falha de comunicação.
- Timeout.
- Resultado de gravação incerto.
- Fonte de leitura incompatível com retry.
- Tratamento de recursos temporários, quando aplicável.

### Leitura

- Leitura bem-sucedida.
- Objeto inexistente.
- Acesso negado.
- Timeout.
- Resposta parcial.
- Limite de tamanho excedido.
- Limpeza de recursos após falha.

### Metadados e existência

- Consulta bem-sucedida.
- Metadados opcionais ausentes.
- Objeto confirmado como existente.
- Objeto confirmado como inexistente.
- Acesso negado não convertido em false.
- Indisponibilidade não convertida em false.

### Integridade

- SHA-256 conhecido.
- Objeto íntegro.
- Digest divergente.
- Digest malformado.
- Tamanho divergente.
- Objeto vazio, quando permitido pelo contrato técnico.
- Conteúdo binário com bytes nulos.
- Processamento incremental.
- Leitura interrompida durante o cálculo.

### Segurança

- Ausência de credenciais nos logs.
- Ausência de conteúdo dos objetos nos logs.
- Rejeição de HTTP em ambientes não autorizados.
- Ausência de rotas públicas de storage.
- Ausência de exclusão comercial na interface.
- Inicialização da aplicação sem storages.

### Tratamento de falhas

- Erros conhecidos do SDK.
- Erros desconhecidos do SDK.
- Falhas transitórias.
- Falhas permanentes.
- Limites de tentativas.
- Ausência de retries ilimitados.

Não criar testes que apenas reproduzam
a implementação sem validar comportamento.

## 31. Testes reais de integração S3

Criar uma suíte específica de integração
utilizando a camada Ruby implementada.

Os testes deverão comunicar-se com os
dois serviços SeaweedFS existentes.

Não considerar os testes Python do RF002
como substitutos da validação Ruby.

Os testes Python deverão ser preservados.

Utilizar projetos Compose isolados ou
infraestrutura descartável.

Utilizar:

- Buckets de teste exclusivos.
- Object keys únicas.
- Dados sintéticos.
- Credenciais DEV.
- Timeouts definidos.

Validar em ambas as instâncias:

- Inicialização do cliente Ruby.
- Autenticação.
- Consulta do bucket.
- Gravação de objeto.
- Recuperação de objeto.
- Consulta de metadados.
- Verificação de existência.
- Verificação SHA-256.
- Preservação de bytes binários.
- Tratamento de credenciais incorretas.
- Isolamento entre os storages.

Testar pelo menos:

- Um objeto de pequeno tamanho.
- Um objeto binário com bytes nulos e altos.
- Um objeto de aproximadamente 40 MiB.

O objeto de 40 MiB deverá ser gerado
durante os testes.

Não versionar arquivos grandes.

Não utilizar conteúdo pessoal real.

O tamanho é uma referência de infraestrutura,
não um limite comercial de vídeo aprovado.

## 32. Testes de falhas reais

Validar a camada Ruby nos seguintes cenários.

### 32.1 Storage primário indisponível

- Parar o storage primário.
- Executar operação contra o primário.
- Confirmar erro de armazenamento apropriado.
- Confirmar que a operação respeita os limites
  de tentativas e comunicação configurados.
- Executar operação contra o secundário.
- Confirmar funcionamento independente.
- Reiniciar o primário.
- Confirmar recuperação da conectividade.

### 32.2 Storage secundário indisponível

Repetir o cenário inverso.

### 32.3 Ambos indisponíveis

- Parar os dois storages.
- Confirmar falhas explícitas nas operações S3.
- Confirmar liveness da API.
- Confirmar readiness da API.
- Confirmar disponibilidade do PostgreSQL.
- Confirmar funcionamento dos workers.
- Restaurar os storages.
- Confirmar recuperação dos objetos de teste.

### 32.4 Divergência de integridade

- Armazenar os mesmos bytes sintéticos
  nos dois storages.
- Alterar exclusivamente um objeto da suíte.
- Verificar os dois objetos utilizando o
  digest original independente.
- Confirmar a divergência no objeto alterado.
- Confirmar integridade do outro objeto.
- Confirmar ausência de reparação automática.

Não alterar dados externos aos testes.

## 33. Testes de concorrência e escalabilidade

Executar o ambiente DEV com:

- Duas instâncias Rails.
- Dois workers.
- Um PostgreSQL.
- Dois storages SeaweedFS.

Validar operações S3 realizadas a partir
de processos independentes.

Demonstrar:

- Acesso compartilhado aos storages.
- Independência das credenciais.
- Gravações concorrentes com object keys distintas.
- Recuperação por uma instância diferente
  daquela que armazenou o objeto.
- Igualdade do SHA-256.
- Ausência de dependência de arquivos locais.
- Ausência de conflito entre clientes.
- Preservação dos health checks.
- Preservação do ambiente base sem storages.

Utilizar runners ou mecanismos internos
de teste.

Não criar endpoints públicos para
demonstrar concorrência.

Não criar jobs comerciais.

Não realizar benchmark ou teste de carga.

## 34. Organização dos testes

Utilizar a estrutura RSpec existente.

Estrutura de referência:

    spec/services/storage/
    spec/integration/storage/
    spec/support/storage/

Preservar:

    tests/storage/
    tests/fixtures/
    tests/interop/

Os testes unitários deverão fazer parte
da rotina padrão de testes.

Os testes que exigem infraestrutura S3
deverão possuir classificação ou mecanismo
explícito de execução seletiva.

Não ignorar silenciosamente testes de
integração quando sua execução for solicitada.

Se a infraestrutura necessária estiver
ausente durante uma execução solicitada,
a suíte deverá informar a falha claramente.

Não introduzir um novo framework de testes.

## 35. Integração contínua

Preservar o workflow principal de CI.

A execução padrão deverá incluir os novos
testes unitários de armazenamento.

Adaptar o workflow Storage DEV existente,
quando apropriado, para incluir os testes
reais de integração Ruby.

Executar os testes de integração S3:

- Quando houver alteração na camada storage.
- Quando houver alteração no cliente S3.
- Quando houver alteração nas dependências
  relacionadas ao armazenamento.
- Quando houver alteração na infraestrutura
  SeaweedFS.
- Quando houver alteração nos testes de storage.
- Quando solicitados manualmente.

Não exigir toda a suíte de infraestrutura
S3 para alterações sem relação com storage.

Utilizar exclusivamente dados sintéticos
e infraestrutura descartável na CI.

Não utilizar credenciais de fornecedores reais.

Não realizar deploy.

Distinguir resultados locais e resultados
da infraestrutura hospedada.

## 36. Documentação

### 36.1 Contrato da camada de armazenamento

Criar:

    docs/architecture/STORAGE_INTERFACE.md

Documentar:

- Objetivo da abstração.
- Responsabilidades dos componentes.
- Interface pública interna.
- Entradas e resultados.
- Operações disponíveis.
- Identificadores de storage.
- Configuração dos clientes.
- Contrato de erros.
- Timeouts.
- Retries.
- Streaming.
- Limites técnicos.
- Tratamento de resultados incertos.
- Verificação de integridade.
- Comportamento em caso de indisponibilidade.
- Restrições de sobrescrita.
- Ausência de exclusão comercial.
- Ausência de replicação automática.
- Limitações conhecidas.

Incluir exemplos de uso exclusivamente
com dados sintéticos.

Os exemplos deverão refletir o código
efetivamente implementado.

### 36.2 STORAGE_ARCHITECTURE.md

Atualizar:

    docs/architecture/STORAGE_ARCHITECTURE.md

Documentar a integração Ruby com S3.

Preservar as informações do RF002.

Atualizar a arquitetura para demonstrar:

- Interface de armazenamento.
- Adaptador S3.
- Configurações independentes.
- Clientes primary e secondary.
- Relação entre API, workers e storages.

Não apresentar fornecedores de produção
como selecionados.

### 36.3 STORAGE_DEV.md

Atualizar:

    docs/operations/STORAGE_DEV.md

Documentar:

- Configuração Ruby.
- Variáveis de ambiente.
- Preparação explícita dos buckets.
- Execução de testes unitários.
- Execução de testes reais de integração.
- Validação de conectividade.
- Diagnóstico de falhas.
- Comportamento dos retries.
- Recuperação dos serviços.
- Limpeza exclusiva de objetos de teste.

Não recomendar a remoção rotineira
de volumes.

### 36.4 README.md

Atualizar o README principal.

Incluir:

- Dependência AWS SDK S3.
- Configuração dos storages.
- Preparação dos buckets DEV.
- Comandos de execução dos novos testes.
- Execução com e sem SeaweedFS.

Preservar os procedimentos anteriores.

### 36.5 ADR

Criar o próximo ADR disponível.

Título de referência:

    ADR-003 — Abstração de armazenamento S3

Registrar:

- Escolha de aws-sdk-s3.
- Desacoplamento da aplicação.
- Configuração independente dos storages.
- Seleção explícita de storage.
- Contrato de integridade.
- Timeouts e retries.
- Tratamento de resultados incertos.
- Limitações de compatibilidade.
- Ausência de exclusão comercial.
- Consequências e alternativas relevantes.

Não ratificar decisões pendentes.

### 36.6 Demais documentos

Revisar o SCALABILITY.md.

Atualizar somente quando necessário.

Preservar os documentos oficiais do projeto.

Não alterar os contratos criptográficos.

Não alterar a documentação de banco de dados
sem alterações efetivas no banco.

Não alterar o OpenAPI para documentar
interfaces internas como endpoints HTTP.

Revisar AGENTS.md apenas se houver necessidade
de incorporar uma nova diretriz permanente.

### 36.7 Changelog

Atualizar:

    CHANGELOG.md

Registrar a versão de referência 0.3.0,
conforme a estratégia de versionamento existente.

## 37. Qualidade e regressão

Executar obrigatoriamente:

- RSpec.
- RuboCop.
- Brakeman.
- Bundler Audit.
- Testes de integração S3 pertinentes.
- Validação dos arquivos Compose.
- Validação do contrato OpenAPI existente.

Preservar os testes dos RF001 e RF002.

Como este RF introduz uma dependência nova,
executar as verificações de vulnerabilidades
de dependências Ruby.

Registrar o alcance e as limitações
das verificações de segurança.

Não desabilitar verificações apenas
para obter aprovação.

Não modificar código não relacionado
ao requisito.

Não utilizar credenciais reais nos testes.

## 38. Restrições de escopo

Não implementar neste requisito:

- Modelagem comercial do banco.
- Tabelas de objetos.
- Tabelas de réplicas.
- Cadastro de usuários.
- Autenticação de usuários.
- Autorização comercial.
- Cadastro de cápsulas.
- Cadastro de depósitos.
- Upload comercial.
- Upload direto do navegador para S3.
- Download comercial.
- Reprodução de vídeos.
- URLs pré-assinadas.
- Active Storage.
- Processamento FFmpeg.
- Compressão de vídeo.
- Criptografia AES-256-GCM.
- Derivação HKDF.
- Gerenciamento de nonces.
- Cofre de chaves.
- Provisionamento de chaves.
- Escrita redundante automática.
- Failover automático.
- Reparação automática.
- Exclusão comercial de objetos.
- Object Lock.
- Políticas definitivas de retenção.
- Storage frio.
- Multipart upload como funcionalidade explícita.
- Backup automático.
- PITR.
- Disaster Recovery.
- Endpoints de armazenamento.
- Infraestrutura de STAGING.
- Infraestrutura de PROD.
- Fornecedores externos definitivos.
- Kubernetes.
- Balanceador de carga.

Não resolver unilateralmente:

- PD-01.
- PD-08.
- PD-09.
- PD-10.
- PD-11.
- PD-21.

Registrar conflitos ou ausências documentais
sem inventar decisões oficiais.

## 39. Critérios de aceitação

O RF003 será considerado concluído quando:

- [ ] A gem aws-sdk-s3 estiver instalada e versionada.
- [ ] A camada de armazenamento estiver implementada.
- [ ] A integração S3 estiver encapsulada.
- [ ] Os clientes primary e secondary forem independentes.
- [ ] As configurações estiverem externalizadas.
- [ ] As credenciais estiverem protegidas.
- [ ] A preparação dos buckets DEV for explícita e idempotente.
- [ ] A gravação de objetos estiver funcional.
- [ ] A leitura de objetos estiver funcional.
- [ ] A consulta de metadados estiver funcional.
- [ ] A verificação de existência estiver funcional.
- [ ] A verificação de conectividade estiver funcional.
- [ ] A verificação SHA-256 estiver funcional.
- [ ] Objetos binários forem preservados integralmente.
- [ ] O tratamento de resultados incertos estiver implementado.
- [ ] Os erros específicos do SDK estiverem encapsulados.
- [ ] Os timeouts estiverem configuráveis.
- [ ] Os retries estiverem limitados.
- [ ] O consumo de memória estiver controlado e documentado.
- [ ] A ausência de um objeto não for confundida
      com indisponibilidade.
- [ ] A indisponibilidade não for confundida com corrupção.
- [ ] A divergência de SHA-256 for detectada.
- [ ] Os testes unitários estiverem aprovados.
- [ ] Os testes unitários não dependerem de SeaweedFS.
- [ ] Os testes Ruby com ambos os storages estiverem aprovados.
- [ ] O objeto sintético de aproximadamente 40 MiB
      estiver validado.
- [ ] Os testes de indisponibilidade estiverem aprovados.
- [ ] A escalabilidade horizontal estiver preservada.
- [ ] A composição base funcionar sem SeaweedFS.
- [ ] Os health checks existentes forem preservados.
- [ ] A regressão dos requisitos anteriores estiver aprovada.
- [ ] O RuboCop estiver aprovado.
- [ ] As verificações de segurança estiverem executadas.
- [ ] A CI estiver adequada aos novos testes.
- [ ] A documentação da interface estiver completa.
- [ ] A documentação operacional estiver atualizada.
- [ ] O README estiver atualizado.
- [ ] O ADR estiver registrado.
- [ ] O CHANGELOG estiver atualizado.
- [ ] Nenhum endpoint comercial tiver sido criado.
- [ ] Nenhuma exclusão comercial tiver sido implementada.
- [ ] Nenhuma funcionalidade fora do escopo tiver sido
      implementada.

## 40. Relatório de implementação

Criar:

    docs/rf/RF003.md

O relatório deverá conter:

1. Resumo da implementação.
2. Versão da gem aws-sdk-s3.
3. Dependências adicionadas.
4. Referências oficiais consultadas.
5. Arquitetura efetivamente implementada.
6. Responsabilidades dos componentes.
7. Arquivos criados.
8. Arquivos modificados.
9. Configuração dos clientes.
10. Configuração dos buckets.
11. Operações disponíveis.
12. Contrato de resultados.
13. Contrato de erros.
14. Estratégia de streaming.
15. Limites técnicos.
16. Estratégia de integridade.
17. Política de timeouts.
18. Política de retries.
19. Tratamento de resultados incertos.
20. Compatibilidade com SeaweedFS.
21. Resultados dos testes unitários.
22. Resultados dos testes reais de integração.
23. Resultados dos testes de integridade.
24. Resultados dos testes de indisponibilidade.
25. Resultados dos testes de concorrência.
26. Resultados da regressão.
27. Resultado do RuboCop.
28. Resultado das verificações de segurança.
29. Configuração da CI.
30. Limitações identificadas.
31. Testes não executados e justificativas.
32. Decisões técnicas tomadas.
33. Documentação atualizada.
34. Pendências e conflitos documentais.
35. Checklist dos critérios de aceitação.

Não registrar credenciais ou segredos.

Não declarar como aprovado um teste
que não foi executado.

Não omitir falhas ou limitações.

Não iniciar automaticamente o RF004.

## 41. Resultado esperado

Ao concluir o RF003, a Capsule API deverá possuir
uma camada de armazenamento S3 funcional,
documentada, reutilizável e independente
do fornecedor concreto.

A aplicação deverá conseguir armazenar,
recuperar e verificar objetos binários
nos dois storages DEV.

As operações deverão possuir tratamento
explícito de falhas, limites de comunicação
e verificação independente de integridade.

A arquitetura deverá permanecer compatível
com múltiplas APIs e múltiplos workers.

A camada deverá servir como fundação para
os futuros requisitos de criptografia,
redundância, preservação e recuperação.

Nenhuma regra comercial deverá ser
implementada nesta entrega.