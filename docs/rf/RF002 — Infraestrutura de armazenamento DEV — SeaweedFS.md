# RF002 — Infraestrutura de armazenamento DEV — SeaweedFS

## 1. Identificação

- Projeto: Capsule API
- Repositório: capsule-api
- Requisito: RF002
- Título: Infraestrutura de armazenamento DEV — SeaweedFS
- Dependência: RF001
- Versão de referência: 0.2.0
- Ambiente: DEV

## 2. Objetivo

Implementar uma infraestrutura local de armazenamento
de objetos compatível com a API S3, utilizando duas
instâncias independentes do SeaweedFS.

A infraestrutura deverá permitir simular:

- Armazenamento de objetos.
- Persistência de arquivos.
- Armazenamento redundante.
- Indisponibilidade de um storage.
- Falhas de comunicação.
- Verificação de integridade.
- Recuperação de arquivos.

O SeaweedFS será utilizado exclusivamente no ambiente
de desenvolvimento.

A aplicação deverá permanecer independente do fornecedor
de armazenamento.

Não implementar a integração comercial ou operacional
do Rails com S3 neste requisito.

## 3. Documentação de referência

Consultar:

- AGENTS.md.
- docs/project/PROJECT_SPECIFICATION.md.
- docs/project/ARCHITECTURE.md.
- docs/project/SECURITY.md.
- docs/project/PENDING_DECISIONS.md.
- docs/architecture/SCALABILITY.md.
- docs/rf/RF001.md.
- README.md.

Consultar somente as seções relevantes ao requisito.

Preservar as decisões arquiteturais e a infraestrutura
já validada no RF001.

Não modificar unilateralmente decisões oficiais.

Não selecionar fornecedores de armazenamento de produção.

## 4. Dependências e preservação do RF001

Antes de implementar:

- Analisar a configuração Docker existente.
- Analisar as redes e volumes existentes.
- Analisar os health checks existentes.
- Analisar o procedimento de preparação do PostgreSQL.
- Analisar a configuração de réplicas da API.
- Analisar as variáveis de ambiente existentes.
- Analisar os testes e documentação do RF001.

Preservar:

- Rails API Only.
- PostgreSQL.
- Puma.
- Solid Queue.
- Separação entre API e worker.
- Execução com usuário não privilegiado.
- Persistência do PostgreSQL.
- Isolamento do banco de testes.
- Migrações controladas.
- Escalabilidade horizontal da API.
- Escalabilidade independente dos workers.
- Endpoints de health check existentes.

Não atualizar dependências do RF001 sem necessidade
técnica diretamente relacionada a este requisito.

## 5. Tecnologia de armazenamento

Utilizar SeaweedFS com interface compatível com S3.

Selecionar uma versão:

- Estável.
- Disponível em imagem de origem confiável.
- Compatível com a arquitetura do ambiente DEV.
- Compatível com autenticação S3.
- Compatível com persistência de objetos.
- Compatível com as operações exigidas neste RF.

Consultar a documentação oficial da versão selecionada.

Referências:

- https://github.com/seaweedfs/seaweedfs
- https://hub.docker.com/r/chrislusf/seaweedfs

Fixar explicitamente a versão da imagem Docker.

Não utilizar a tag latest.

Registrar a versão e as limitações identificadas.

Utilizar a topologia mais simples suportada pela versão
selecionada que permita executar uma instância completa
e independente com interface S3.

Não criar um cluster distribuído complexo neste RF.

## 6. Organização do Docker Compose

Separar as configurações compartilhadas das
configurações exclusivas do ambiente DEV.

Estrutura pretendida:

    compose.yaml
    compose.dev.yaml
    compose.replicas.yaml

### 6.1 compose.yaml

Conter a configuração base compartilhável dos serviços:

- app.
- worker.
- db.

Não incluir SeaweedFS neste arquivo.

Não incluir dependência obrigatória dos serviços
app ou worker em relação ao SeaweedFS.

A configuração base não deverá ser considerada
uma configuração homologada de produção.

### 6.2 compose.dev.yaml

Conter:

- Configurações exclusivas de desenvolvimento.
- Publicação local de portas, quando aplicável.
- storage-primary.
- storage-secondary.
- Redes privadas de armazenamento.
- Volumes independentes dos storages.
- Configurações locais necessárias.

O SeaweedFS deverá ser declarado exclusivamente
na configuração de desenvolvimento.

### 6.3 compose.replicas.yaml

Preservar a capacidade de executar múltiplas
instâncias da API e múltiplos workers.

Adaptar o arquivo existente, quando necessário,
à nova organização dos arquivos Compose.

Garantir que a combinação dos arquivos não cause:

- Conflito de portas.
- Alteração involuntária dos volumes.
- Perda de dados.
- Execução concorrente de migrações.
- Dependências circulares.
- Exposição pública dos storages.

### 6.4 Ambientes futuros

Reservar conceitualmente a possibilidade de:

    compose.staging.yaml
    compose.production.yaml

Não criar configurações fictícias de staging ou produção.

Não provisionar infraestrutura desses ambientes.

Não definir fornecedores externos neste requisito.

### 6.5 Comandos esperados

Infraestrutura base:

    docker compose up -d

Ambiente DEV completo:

    docker compose -f compose.yaml -f compose.dev.yaml up -d

Ambiente DEV com múltiplas instâncias:

    docker compose \
      -f compose.yaml \
      -f compose.dev.yaml \
      -f compose.replicas.yaml \
      up -d --scale app=2 --scale worker=2

Adequar os procedimentos de preparação do banco,
testes, inicialização e encerramento à nova estrutura.

Documentar e validar os comandos efetivamente utilizados.

## 7. Storage primário

Criar o serviço:

    storage-primary

Responsabilidades:

- Disponibilizar uma interface S3.
- Armazenar objetos sintéticos de desenvolvimento.
- Permitir gravação e leitura de objetos.
- Garantir persistência após recriação do container.
- Permitir verificação de integridade.

Configurar:

- Imagem SeaweedFS com versão fixada.
- Endpoint S3 próprio.
- Credenciais próprias.
- Volume persistente próprio.
- Health check.
- Rede privada de armazenamento.
- Configurações externalizadas.

Endpoint interno de referência:

    http://storage-primary:8333

A porta poderá ser ajustada conforme a documentação
da versão selecionada.

Não publicar portas no host por padrão.

## 8. Storage secundário

Criar o serviço:

    storage-secondary

Responsabilidades:

- Disponibilizar uma segunda interface S3.
- Armazenar objetos sintéticos independentemente
  do storage primário.
- Permitir testes de redundância.
- Permitir testes de recuperação.
- Permanecer operacional durante falhas do primário.

Configurar:

- Imagem SeaweedFS com versão fixada.
- Endpoint S3 próprio.
- Credenciais próprias.
- Volume persistente próprio.
- Health check.
- Rede privada de armazenamento.
- Configurações externalizadas.

Endpoint interno de referência:

    http://storage-secondary:8333

Não publicar portas no host por padrão.

## 9. Independência dos storages

Os dois serviços deverão representar instâncias
completas e independentes.

Não compartilhar entre eles:

- Diretórios de dados.
- Volumes persistentes.
- Metadados internos.
- Master servers.
- Filers.
- Processos S3.
- Credenciais.
- Estado interno de armazenamento.

A utilização da mesma imagem Docker é permitida.

A utilização da mesma rede privada é permitida.

Não configurar replicação nativa entre as duas
instâncias do SeaweedFS.

A futura redundância será coordenada pela aplicação
por meio da abstração de armazenamento.

A indisponibilidade de um storage não deverá
impedir o funcionamento do outro.

Registrar que os dois storages no mesmo host
não oferecem redundância física.

## 10. Persistência

Criar volumes nomeados independentes.

Nomes de referência:

    storage-primary-data
    storage-secondary-data

Garantir a persistência de todos os componentes
necessários à recuperação dos objetos, incluindo
dados e metadados internos do SeaweedFS.

Não persistir somente os arquivos de volume
ignorando os metadados necessários à leitura.

Validar a persistência mediante:

- Reinicialização dos serviços.
- Parada e inicialização.
- Remoção e recriação dos containers.
- Verificação dos objetos previamente gravados.

Não remover volumes existentes do PostgreSQL.

Não utilizar comandos destrutivos em dados existentes.

Os testes de persistência deverão utilizar projetos
Compose isolados ou ambientes descartáveis.

## 11. Redes Docker

Criar uma rede privada dedicada ao armazenamento.

Nome de referência:

    storage

Permitir acesso interno aos storages pelos processos
que futuramente necessitarão utilizar a interface S3.

Preservar a segmentação de rede do RF001.

Os serviços SeaweedFS não deverão possuir acesso
à rede pública de entrada HTTP da aplicação.

Não publicar no host:

- Interface S3.
- Interfaces administrativas.
- Portas internas do master.
- Portas internas dos filers.
- Portas internas dos volume servers.
- Interfaces de diagnóstico.

Caso seja necessário acesso temporário pelo host
para diagnóstico, documentar um override opcional
restrito ao loopback.

Não habilitar esse acesso por padrão.

Não exigir comunicação externa para a operação
normal do armazenamento local.

O download inicial das imagens e dependências
poderá exigir conexão com a internet.

## 12. Credenciais e segurança

Configurar autenticação S3 para ambas as instâncias.

Cada storage deverá possuir credenciais próprias.

Não permitir acesso anônimo aos objetos privados.

Não permitir operações sem autenticação quando
estas exigirem credenciais S3.

Validar que credenciais do storage primário não
autorizem acesso ao storage secundário.

Validar que credenciais do storage secundário não
autorizem acesso ao storage primário.

As credenciais deverão ser:

- Externalizadas.
- Independentes.
- Substituíveis.
- Protegidas contra versionamento acidental.
- Exclusivas do ambiente DEV.

Não utilizar credenciais reais de produção.

Não incluir segredos reais:

- No Dockerfile.
- Nos arquivos Compose versionados.
- Em fixtures.
- Em logs.
- Em scripts.
- Em documentação.
- Nos resultados dos testes.

Valores sintéticos em exemplos e testes são permitidos.

Caso o SeaweedFS exija arquivos de configuração
contendo credenciais, utilizar um mecanismo compatível
com a versão selecionada para materializar ou montar
esses arquivos de forma segura.

Não versionar os arquivos gerados contendo credenciais.

Aplicar menor privilégio aos processos e identidades.

Utilizar usuário não privilegiado nos containers
quando suportado pela imagem selecionada.

Caso exista limitação técnica, documentar:

- Motivo.
- Privilégios necessários.
- Riscos.
- Medidas compensatórias.

Não utilizar containers em modo privilegiado.

Não montar o socket Docker nos containers de storage.

## 13. Variáveis de ambiente

Atualizar o arquivo:

    .env.example

Adicionar as variáveis necessárias à infraestrutura
de armazenamento.

Nomenclatura de referência:

    STORAGE_PRIMARY_ENDPOINT
    STORAGE_PRIMARY_ACCESS_KEY_ID
    STORAGE_PRIMARY_SECRET_ACCESS_KEY

    STORAGE_SECONDARY_ENDPOINT
    STORAGE_SECONDARY_ACCESS_KEY_ID
    STORAGE_SECONDARY_SECRET_ACCESS_KEY

As configurações poderão ser complementadas com:

    STORAGE_PRIMARY_REGION
    STORAGE_SECONDARY_REGION

Documentar a necessidade de endereçamento S3
path-style quando aplicável à versão selecionada.

Evitar configurações de armazenamento espalhadas
desnecessariamente pelo projeto.

Não implementar ainda um inicializador S3 no Rails.

Não adicionar a gem aws-sdk-s3 neste requisito.

A configuração definitiva da interface Ruby será
tratada no RF003.

Preservar a proteção dos arquivos de ambiente
estabelecida no RF001.

## 14. Buckets de desenvolvimento

Validar a criação e utilização de buckets privados.

Utilizar um bucket sintético destinado aos testes
de infraestrutura em cada storage.

Nome de referência:

    capsule-dev-infrastructure-test

Os buckets poderão possuir o mesmo nome porque
pertencem a instâncias independentes.

Disponibilizar um procedimento documentado e
reproduzível para criação dos buckets de teste.

O procedimento deverá ser idempotente.

A repetição do procedimento não deverá:

- Apagar objetos existentes.
- Recriar volumes.
- Invalidar credenciais.
- Sobrescrever configurações inesperadamente.

Não definir ainda a organização comercial definitiva
dos buckets de vídeos temporários, selados ou liberados.

Não implementar políticas definitivas de retenção.

Não utilizar regras automáticas de expiração.

Não implementar Object Lock neste requisito.

## 15. Compatibilidade S3

Validar as operações necessárias à infraestrutura:

- CreateBucket.
- HeadBucket.
- ListObjectsV2.
- PutObject.
- HeadObject.
- GetObject.
- DeleteObject.

DeleteObject deverá ser utilizado exclusivamente
sobre objetos sintéticos criados pelos próprios testes.

Utilizar ferramenta ou cliente de referência
compatível com S3.

O cliente de teste deverá executar em ambiente
isolado e possuir versão identificável.

Não adicionar dependências comerciais ao Rails
somente para executar os testes de infraestrutura.

Não depender de serviços externos de armazenamento.

Documentar as limitações de compatibilidade S3
identificadas.

Não assumir que compatibilidade com S3 significa
suporte integral a todos os recursos da Amazon S3.

## 16. Teste de integridade

Criar objetos sintéticos para validar o armazenamento.

Utilizar pelo menos:

- Um objeto de pequeno tamanho.
- Um objeto binário de aproximadamente 40 MB.

O objeto de aproximadamente 40 MB representa
a ordem de grandeza esperada dos vídeos futuros.

Esse tamanho é exclusivamente uma referência
de teste de infraestrutura.

Não representa a aprovação de um limite comercial
ou parâmetro definitivo de processamento de vídeo.

Os arquivos deverão ser gerados durante os testes.

Não versionar arquivos binários grandes.

Não utilizar vídeos ou informações pessoais reais.

Para cada objeto:

1. Gerar os bytes sintéticos.
2. Calcular SHA-256 antes do armazenamento.
3. Gravar no storage primário.
4. Gravar os mesmos bytes no storage secundário.
5. Recuperar o objeto do storage primário.
6. Recuperar o objeto do storage secundário.
7. Calcular SHA-256 dos objetos recuperados.
8. Comparar os resultados com o digest original.

O teste deverá confirmar igualdade integral
dos bytes armazenados e recuperados.

Não utilizar ETag como substituto do SHA-256.

Não implementar criptografia neste requisito.

Não utilizar MASTER ou Capsule Keys.

## 17. Health checks

Configurar health checks para:

- storage-primary.
- storage-secondary.

As verificações deverão refletir a disponibilidade
da instância de armazenamento.

Não considerar saudável um serviço somente
porque seu processo está em execução.

Utilizar mecanismos oficialmente suportados
pela versão selecionada.

Sempre que possível, validar a disponibilidade
da interface S3 e dos componentes necessários
ao armazenamento.

Distinguir:

- Processo em execução.
- Interface S3 disponível.
- Capacidade autenticada de realizar operações.

A validação autenticada de gravação e leitura
deverá existir nos testes de integração.

Os health checks deverão possuir:

- Timeout.
- Intervalo.
- Número de tentativas.
- Período inicial adequado.

Não expor credenciais nos health checks.

Não executar gravações recorrentes de arquivos
grandes como mecanismo de health check.

### 17.1 Health checks da Capsule API

Preservar:

    GET /api/v1/health/live
    GET /api/v1/health/ready

A indisponibilidade dos storages não deverá
alterar o comportamento existente desses endpoints.

Não adicionar dependência obrigatória de storage
ao readiness global da API neste requisito.

A estratégia de disponibilidade por funcionalidade
será definida durante a integração do armazenamento.

## 18. Testes de indisponibilidade

Implementar testes reproduzíveis para os seguintes
cenários.

### 18.1 Storage primário indisponível

1. Gravar o mesmo objeto nos dois storages.
2. Parar storage-primary.
3. Confirmar indisponibilidade do primário.
4. Recuperar o objeto do secundário.
5. Validar SHA-256.
6. Reiniciar storage-primary.
7. Confirmar recuperação da disponibilidade.
8. Confirmar persistência do objeto no primário.

### 18.2 Storage secundário indisponível

1. Gravar o mesmo objeto nos dois storages.
2. Parar storage-secondary.
3. Confirmar indisponibilidade do secundário.
4. Recuperar o objeto do primário.
5. Validar SHA-256.
6. Reiniciar storage-secondary.
7. Confirmar recuperação da disponibilidade.
8. Confirmar persistência do objeto no secundário.

### 18.3 Ambos os storages indisponíveis

1. Parar os dois storages.
2. Confirmar que ambos estão indisponíveis.
3. Confirmar que a API permanece operacional.
4. Confirmar que PostgreSQL permanece operacional.
5. Confirmar que os workers permanecem operacionais.
6. Validar os health checks existentes do Rails.
7. Reiniciar os storages.
8. Confirmar recuperação dos objetos armazenados.

Os testes deverão possuir timeout definido.

Não permitir esperas infinitas.

Não implementar fallback automático no Rails.

## 19. Teste de corrupção e recuperação

Validar conceitualmente a capacidade de identificar
uma cópia divergente e recuperar os bytes corretos.

Procedimento:

1. Gerar um objeto sintético.
2. Calcular seu SHA-256 original.
3. Gravar uma cópia em cada storage.
4. Substituir exclusivamente a cópia sintética
   de um storage por conteúdo divergente.
5. Recuperar os dois objetos.
6. Identificar a cópia divergente por SHA-256.
7. Recuperar os bytes íntegros da outra instância.
8. Restaurar a cópia sintética divergente.
9. Confirmar igualdade dos digests.

A recuperação será executada pelo mecanismo
de teste de infraestrutura.

Não implementar serviços comerciais de reparação.

Não manipular diretamente arquivos internos
do SeaweedFS para simular corrupção.

Não alterar objetos externos aos testes.

## 20. Validação de escalabilidade

Preservar a escalabilidade demonstrada no RF001.

Validar a execução de:

- Duas instâncias da API.
- Dois workers.
- Um PostgreSQL.
- Um storage primário.
- Um storage secundário.

Demonstrar que:

- As instâncias Rails inicializam corretamente.
- Os workers inicializam corretamente.
- As instâncias compartilham o PostgreSQL.
- Os endpoints de saúde permanecem operacionais.
- Os storages permanecem independentes.
- Os processos autorizados conseguem alcançar
  os endpoints S3 pela rede interna.
- A configuração não depende de volumes locais
  exclusivos de uma instância Rails.
- Não há conflitos de portas.
- Não há dependência de container_name fixo.
- Não existem migrações automáticas concorrentes.

A quantidade de storages não deverá aumentar
automaticamente com a quantidade de APIs ou workers.

Não realizar testes de carga neste requisito.

## 21. Isolamento entre ambientes

Validar a composição base:

    docker compose -f compose.yaml config

Confirmar que os serviços SeaweedFS não fazem
parte da composição base.

Validar a composição DEV:

    docker compose \
      -f compose.yaml \
      -f compose.dev.yaml \
      config

Confirmar a presença dos dois storages.

Garantir que:

- SeaweedFS não seja incorporado à imagem Rails.
- O Dockerfile da API não instale SeaweedFS.
- A imagem Rails não dependa da imagem SeaweedFS.
- O app não dependa obrigatoriamente dos storages.
- O worker não dependa obrigatoriamente dos storages.
- A composição base possa ser executada sem SeaweedFS.

Não utilizar RAILS_ENV como único mecanismo
para decidir quais containers serão provisionados.

O provisionamento dos containers deverá ser
controlado explicitamente pela composição Docker.

STAGING e PROD permanecem fora deste requisito.

## 22. Estrutura de arquivos

Estrutura de referência:

    capsule-api/
    ├── compose.yaml
    ├── compose.dev.yaml
    ├── compose.replicas.yaml
    ├── .env.example
    ├── infra/
    │   └── seaweedfs/
    │       └── README.md
    ├── tests/
    │   ├── fixtures/
    │   ├── interop/
    │   └── infrastructure/
    │       └── storage/
    └── docs/
        ├── architecture/
        │   ├── SCALABILITY.md
        │   └── STORAGE_ARCHITECTURE.md
        ├── operations/
        │   └── STORAGE_DEV.md
        ├── adr/
        └── rf/
            └── RF002.md

A estrutura é uma referência.

Adaptar os nomes dos arquivos e scripts conforme
a implementação efetiva.

Não criar arquivos vazios desnecessariamente.

Preservar os verificadores criptográficos
herdados do Capsule Key Manager.

Preservar os testes Rails existentes em spec/.

Não introduzir um novo framework de testes
sem necessidade técnica.

## 23. Documentação

### 23.1 STORAGE_ARCHITECTURE.md

Criar:

    docs/architecture/STORAGE_ARCHITECTURE.md

Documentar:

- Objetivo da infraestrutura de armazenamento.
- SeaweedFS no ambiente DEV.
- Compatibilidade S3.
- Topologia selecionada.
- Independência dos storages.
- Endpoints internos.
- Redes.
- Persistência.
- Autenticação.
- Fronteiras de confiança.
- Limitações da infraestrutura local.
- Separação entre DEV, STAGING e PROD.
- Relação futura com a abstração S3 do Rails.

Registrar que fornecedores de produção
permanecem pendentes de aprovação.

Registrar que redundância lógica no mesmo host
não equivale a backup ou redundância física.

### 23.2 STORAGE_DEV.md

Criar:

    docs/operations/STORAGE_DEV.md

Documentar:

- Pré-requisitos.
- Versão SeaweedFS utilizada.
- Configuração das credenciais.
- Inicialização dos serviços.
- Criação dos buckets.
- Verificação de disponibilidade.
- Execução dos testes.
- Simulação de indisponibilidade.
- Recuperação dos serviços.
- Verificação de persistência.
- Solução de problemas.
- Encerramento seguro.

Alertar sobre comandos destrutivos, incluindo
a remoção de volumes Docker.

Não recomendar comandos destrutivos como
procedimento rotineiro de manutenção.

### 23.3 README.md

Atualizar o README principal.

Documentar:

- Nova organização dos arquivos Compose.
- Inicialização da infraestrutura base.
- Inicialização do ambiente DEV completo.
- Execução com múltiplas instâncias.
- Configuração de ambiente.
- Verificação dos storages.
- Execução dos testes de infraestrutura.

Preservar os procedimentos existentes do RF001.

### 23.4 ADR

Criar um novo ADR utilizando a próxima
numeração disponível no repositório.

Registrar:

- A escolha do SeaweedFS para DEV.
- A versão selecionada.
- A topologia utilizada.
- A utilização de duas instâncias independentes.
- A separação dos arquivos Compose.
- A independência da aplicação em relação
  aos fornecedores de armazenamento.
- As limitações de compatibilidade S3.
- As limitações de redundância física.
- As consequências operacionais.

Não apresentar decisões pendentes como aprovadas.

### 23.5 SCALABILITY.md

Atualizar somente quando necessário para
refletir a infraestrutura de armazenamento.

Registrar que as APIs e workers poderão
compartilhar os mesmos serviços S3.

### 23.6 AGENTS.md

Revisar o arquivo existente.

Atualizar somente se necessário para incorporar
diretrizes permanentes relacionadas à separação
dos ambientes e ao armazenamento.

Não duplicar toda a documentação de storage
no AGENTS.md.

### 23.7 CHANGELOG.md

Registrar as alterações correspondentes
à entrega do RF002.

Atualizar a versão de referência para 0.2.0
conforme a estratégia de versionamento existente.

## 24. Testes automatizados

Implementar testes automatizados de infraestrutura
para validar:

- Inicialização dos storages.
- Health checks.
- Autenticação S3.
- Rejeição de credenciais inválidas.
- Rejeição de acesso anônimo.
- Isolamento das credenciais.
- Criação de buckets.
- Gravação de objetos.
- Leitura de objetos.
- Consulta de metadados.
- Listagem de objetos.
- Exclusão de objetos sintéticos.
- Integridade SHA-256.
- Persistência após recriação.
- Independência dos storages.
- Indisponibilidade do primário.
- Indisponibilidade do secundário.
- Indisponibilidade simultânea.
- Recuperação dos serviços.
- Identificação de conteúdo divergente.
- Recuperação de cópia íntegra.
- Isolamento da composição base.

Os testes deverão:

- Utilizar dados sintéticos.
- Ser reproduzíveis.
- Possuir timeout.
- Possuir mensagens claras de falha.
- Utilizar nomes de objetos exclusivos.
- Evitar interferência com outros testes.
- Limpar somente os recursos que criaram.
- Preservar volumes e dados preexistentes.

Os testes deverão falhar quando uma operação
obrigatória não puder ser validada.

Não transformar falhas em resultados aprovados.

## 25. Regressão do RF001

Executar os testes pertinentes do RF001.

Validar obrigatoriamente:

- RSpec.
- RuboCop.
- Health checks Rails.
- Conectividade PostgreSQL.
- Isolamento do banco de testes.
- Processamento de jobs.
- Validade das configurações Compose.
- Inicialização independente de app e worker.

Executar as verificações de segurança existentes
quando houver alteração de código ou dependências
que justifique sua execução.

Preservar a validade do contrato OpenAPI.

Não alterar os endpoints existentes.

Não adicionar endpoints de storage neste RF.

Utilizar as skills de documentação do banco e da API
somente se houver alterações em seus respectivos
domínios documentais.

Não carregar a skill crypto-integration sem
necessidade relacionada ao requisito.

## 26. Integração contínua

Preservar o workflow existente de integração contínua.

Não tornar os testes de infraestrutura SeaweedFS
obrigatórios em toda alteração de código Rails.

Disponibilizar execução específica dos testes
de armazenamento.

A execução deverá ocorrer:

- Quando solicitada manualmente.
- Quando houver alteração relevante na configuração
  dos storages.
- Quando houver alteração nos testes de storage.
- Quando houver alteração de infraestrutura
  diretamente relacionada.

Caso seja criado um workflow específico, utilizar
ambiente isolado e credenciais sintéticas.

Não depender de credenciais reais do GitHub
ou de fornecedores externos.

Não realizar deploy.

Documentar quais testes foram executados localmente
e quais ainda dependem da infraestrutura hospedada.

## 27. Restrições de escopo

Não implementar neste requisito:

- Integração Rails com AWS SDK S3.
- Gem aws-sdk-s3.
- Active Storage.
- Storage services comerciais.
- Upload de vídeos.
- Endpoints de upload.
- Endpoints de download.
- URLs pré-assinadas.
- Replicação automática pela Capsule API.
- Replicação nativa entre os dois SeaweedFS.
- Criptografia AES-256-GCM.
- Derivação HKDF.
- Provisionamento de chaves.
- Gerenciamento de nonces.
- Modelagem de cápsulas.
- Modelagem de depósitos.
- Tabelas comerciais.
- Processamento FFmpeg.
- Políticas definitivas de buckets.
- Object Lock.
- Retenção automática.
- Exclusão automática.
- Backup PostgreSQL.
- PITR.
- Disaster Recovery.
- Storage frio.
- Fornecedores externos de armazenamento.
- Infraestrutura de staging.
- Infraestrutura de produção.
- Kubernetes.
- Balanceador de carga.

Não resolver unilateralmente PD-01, PD-08,
PD-09, PD-11 ou PD-21.

## 28. Critérios de aceitação

O RF002 será considerado concluído quando:

- [ ] SeaweedFS estiver configurado com versão fixada.
- [ ] Existirem duas instâncias independentes.
- [ ] Os dois endpoints S3 estiverem operacionais.
- [ ] Os storages possuírem credenciais independentes.
- [ ] O acesso anônimo estiver bloqueado.
- [ ] Credenciais cruzadas forem rejeitadas.
- [ ] Os volumes persistentes forem independentes.
- [ ] Dados e metadados internos estiverem persistidos.
- [ ] Os objetos sobreviverem à recriação dos containers.
- [ ] As portas dos storages não estiverem publicadas
      por padrão.
- [ ] Os health checks estiverem funcionais.
- [ ] As operações S3 obrigatórias estiverem validadas.
- [ ] O armazenamento de objetos pequenos estiver validado.
- [ ] O armazenamento de objeto binário de aproximadamente
      40 MB estiver validado.
- [ ] A integridade SHA-256 estiver validada.
- [ ] O teste de indisponibilidade do primário estiver aprovado.
- [ ] O teste de indisponibilidade do secundário estiver aprovado.
- [ ] O teste de indisponibilidade simultânea estiver aprovado.
- [ ] O teste de recuperação de conteúdo divergente
      estiver aprovado.
- [ ] A composição base não incluir SeaweedFS.
- [ ] A composição DEV incluir os dois storages.
- [ ] A imagem Rails permanecer independente do SeaweedFS.
- [ ] A API permanecer operacional sem os storages.
- [ ] O worker permanecer operacional sem os storages.
- [ ] A escalabilidade do RF001 estiver preservada.
- [ ] Os testes pertinentes do RF001 estiverem aprovados.
- [ ] A documentação arquitetural estiver atualizada.
- [ ] A documentação operacional estiver atualizada.
- [ ] O README estiver atualizado.
- [ ] O ADR estiver registrado.
- [ ] O CHANGELOG estiver atualizado.
- [ ] Nenhuma funcionalidade fora do escopo tiver sido
      implementada.

## 29. Relatório de implementação

Criar:

    docs/rf/RF002.md

O relatório deverá conter:

1. Resumo da implementação.
2. Versão do SeaweedFS.
3. Referências oficiais consultadas.
4. Topologia selecionada.
5. Arquivos criados.
6. Arquivos modificados.
7. Configuração dos serviços Docker.
8. Configuração de redes.
9. Configuração de volumes.
10. Mecanismo de autenticação.
11. Operações S3 validadas.
12. Resultados dos testes de integridade.
13. Resultados dos testes de persistência.
14. Resultados dos testes de indisponibilidade.
15. Resultados dos testes de recuperação.
16. Resultados dos testes de isolamento.
17. Resultados dos testes de escalabilidade.
18. Resultados da regressão do RF001.
19. Limitações de compatibilidade identificadas.
20. Limitações de segurança identificadas.
21. Testes não executados e justificativas.
22. Decisões técnicas tomadas.
23. Documentação atualizada.
24. Pendências e conflitos documentais.
25. Checklist dos critérios de aceitação.

Não registrar credenciais ou segredos.

Não declarar como aprovado um teste não executado.

Não omitir falhas ou limitações.

Não iniciar automaticamente o RF003.

## 30. Resultado esperado

Ao concluir o RF002, a Capsule API deverá possuir
uma infraestrutura de armazenamento local compatível
com S3, composta por duas instâncias independentes
do SeaweedFS.

A infraestrutura deverá permitir validar operações
de armazenamento, persistência, integridade,
indisponibilidade e recuperação de objetos.

Os storages deverão ser provisionados exclusivamente
pela configuração Docker do ambiente DEV.

A Capsule API deverá permanecer independente
do fornecedor de armazenamento.

O projeto estará preparado para receber a camada
de abstração e integração S3 no RF003.