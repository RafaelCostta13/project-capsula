# RF019 — Parâmetros Criptográficos das Cápsulas

## 1. Identificação

- Projeto: Capsule API
- Requisito: RF019
- Versão da aplicação: 0.19.0
- Versão do contrato OpenAPI administrativo: 1.12.0
- Dependência: RF018 concluído.
- Ambiente de implementação e validação: DEV e TEST.

## 2. Objetivo

Implementar a criação, associação, persistência, proteção e
exportação dos parâmetros criptográficos de cada cápsula.

Esses parâmetros serão utilizados pelo Capsule Key Manager
offline para derivar deterministicamente a Capsule Key
correspondente.

Cada cápsula possuirá uma única Capsule Key, responsável
pela criptografia de todos os seus vídeos e mensagens.

O RF019 não realizará a derivação, o cadastro, a custódia
ou a utilização operacional das chaves.

A implementação deverá seguir os contratos criptográficos
existentes, preservando a compatibilidade com o software
Capsule Key Manager sem exigir alterações nele.

## 3. Documentação de referência

Consultar as versões oficiais mais recentes disponíveis
dos seguintes documentos:

- AGENTS.md
- ARCHITECTURE.md
- SECURITY.md
- BUSINESS_RULES.md
- CRYPTOGRAPHIC_CONTRACT.md
- KEY_DERIVATION.md
- CAPSULE_PARAMETERS_FORMAT.md
- CAPSULE_API_INTEGRATION.md
- CAPSULE_KEY_CUSTODY.md
- VERSIONING.md
- PYTHON_RUBY_INTEROPERABILITY.md
- TEST_VECTORS.md
- KEY_RECOVERY.md
- PENDING_DECISIONS.md

Utilizar as skills de documentação e desenvolvimento
aplicáveis ao requisito.

Não realizar alterações em funcionalidades existentes
sem relação direta com o RF019.

## 4. Modelo criptográfico

Preservar integralmente o modelo criptográfico v1:

- MASTER: 32 bytes, exclusivamente offline.
- Capsule Key: 32 bytes por cápsula.
- Derivação: HKDF-SHA256.
- Salt: 32 bytes independentes, gerados por CSPRNG.
- UUID da cápsula: UUID v4.
- Versão criptográfica: 1.
- Geração da chave: 1.
- Versão do formato de exportação: 1.

A Capsule API não deverá receber, armazenar ou utilizar
a MASTER.

A derivação permanecerá sob responsabilidade exclusiva
do Capsule Key Manager offline.

A futura utilização da Capsule Key deverá respeitar
a associação histórica criada neste requisito.

Não modificar a receita HKDF existente:

- IKM: 32 bytes binários da MASTER.
- Salt: 32 bytes originais da cápsula.
- Hash: SHA-256.
- Comprimento da saída: 32 bytes.
- Info: literal "capsule/key", seguido do byte 0x01
  e dos 16 bytes do UUID em ordem de rede.

O campo info possui exatamente 28 bytes.

Não utilizar a representação hexadecimal da MASTER
como entrada binária da derivação.

Não implementar a derivação no runtime da Capsule API.

A receita acima deverá ser utilizada exclusivamente
nos testes independentes de interoperabilidade.

## 5. Criação dos parâmetros criptográficos

Durante a criação administrativa de uma nova cápsula,
o sistema deverá gerar automaticamente seus parâmetros
criptográficos.

A criação da cápsula e de seus parâmetros deverá ocorrer
na mesma transação PostgreSQL.

Em caso de falha na criação dos parâmetros, nenhuma
cápsula parcialmente configurada deverá permanecer.

Cada cápsula deverá receber:

- Seu UUID v4 existente.
- Um salt criptograficamente aleatório de 32 bytes.
- O ambiente criptográfico correspondente.
- O identificador da MASTER.
- A versão criptográfica.
- A geração inicial da chave.
- A data de criação dos parâmetros.

Utilizar SecureRandom ou mecanismo equivalente baseado
no CSPRNG do sistema operacional.

Não utilizar:

- Random convencional.
- Timestamp como salt.
- UUID como substituto do salt.
- Hash de informações comerciais.
- Salt fixo.
- Salt compartilhado entre cápsulas.
- Valores previsíveis.

Caso ocorra uma colisão de salt, a operação deverá falhar
de forma segura, sem modificar registros históricos.

## 6. Configuração do ambiente criptográfico

Adicionar as configurações:

- CAPSULE_CRYPTO_ENVIRONMENT
- CAPSULE_CRYPTO_MASTER_ID

Valores permitidos para o ambiente:

- DEV
- STAGING
- PROD

O ambiente e o Master ID deverão ser definidos
explicitamente.

Não utilizar fallback silencioso entre ambientes.

Para DEV e TEST, utilizar exclusivamente identificadores
e materiais sintéticos.

O ambiente Rails TEST utilizará o identificador
criptográfico DEV, com Master ID sintético específico
para testes e isolamento de seus dados.

A geração de parâmetros em STAGING e PROD deverá
permanecer bloqueada até a autorização operacional
correspondente.

A ausência ou invalidade das configurações deverá
impedir a criação de novos parâmetros.

Não impedir a consulta ou exportação de parâmetros
históricos válidos devido à ausência da configuração
destinada a novas cápsulas.

### 6.1. Master ID

O Master ID representa um identificador público e opaco
da MASTER correspondente.

Não representa a MASTER, um fragmento da MASTER
ou uma prova de sua identidade criptográfica.

Regras:

- Texto UTF-8 válido.
- Não vazio.
- Não composto exclusivamente por espaços em branco.
- Máximo de 256 bytes UTF-8.
- Rejeitar caracteres Unicode da categoria Cc.
- Rejeitar substitutos Unicode inválidos.
- Preservar exatamente o valor recebido.
- Não aplicar trim ou normalização Unicode.
- Não derivar automaticamente a partir da MASTER.

A alteração da configuração de Master ID deverá afetar
somente a criação de parâmetros futuros.

Os parâmetros de cápsulas existentes deverão manter
seus valores originais.

## 7. Persistência dos parâmetros

Criar a tabela:

capsule_key_parameters

Estrutura mínima:

- id: UUID, chave primária.
- capsule_id: UUID, obrigatório.
- environment: texto, obrigatório.
- master_id: texto, obrigatório.
- salt: bytea, obrigatório.
- crypto_version: inteiro, obrigatório.
- key_generation: inteiro, obrigatório.
- created_at: timestamp, obrigatório.

Não adicionar updated_at, pois os parâmetros serão
imutáveis.

Não duplicar informações comerciais da cápsula.

O campo capsule_id deverá referenciar o UUID da cápsula,
com chave estrangeira restritiva.

### 7.1. Constraints

Implementar no PostgreSQL:

- NOT NULL nos campos obrigatórios.
- Chave estrangeira com exclusão restritiva.
- Unicidade de capsule_id + key_generation.
- Unicidade do salt.
- Salt com exatamente 32 bytes.
- Environment limitado a DEV, STAGING ou PROD.
- Master ID com tamanho máximo de 256 bytes.
- Master ID não vazio.
- Crypto version igual a 1.
- Key generation igual a 1.

Aplicar as validações Unicode completas do Master ID
também na camada de aplicação.

A estrutura não deverá conter:

- MASTER.
- Capsule Key.
- KEK.
- Capsule Key encapsulada.
- Fingerprint de chave secreta.
- Nonce.
- Contador de nonces.
- Orçamento criptográfico.
- Dados de autenticação da chave.

A persistência de chaves operacionais será implementada
em requisito posterior.

## 8. Imutabilidade dos parâmetros criptográficos

Após sua criação, os seguintes dados não poderão
ser modificados:

- UUID da cápsula.
- Environment.
- Master ID.
- Salt.
- Crypto version.
- Key generation.
- Associação entre parâmetros e cápsula.
- Data original de criação dos parâmetros.

Garantir a imutabilidade na camada de aplicação
e no PostgreSQL.

Não depender exclusivamente de validações Active Record.

Utilizar constraints, permissões e mecanismos de proteção
do PostgreSQL adequados ao modelo existente.

Os papéis operacionais não poderão modificar, excluir
ou truncar os registros dos parâmetros criptográficos.

A proteção do UUID deverá resolver a pendência RT001,
conforme o mecanismo de rastreamento técnico existente.

Alterações comerciais permitidas na cápsula não deverão
produzir nenhuma alteração nos parâmetros criptográficos.

Exemplos:

- Nome.
- Descrição.
- Capa.
- Preço.
- Data de abertura, quando permitida.
- Estado administrativo.

A exclusão de uma cápsula não deverá causar exclusão
em cascata de seus parâmetros.

Não implementar rotação de Capsule Key.

Não permitir incrementar key_generation arbitrariamente.

Incrementar key_generation ou alterar master_id não
produz, isoladamente, uma nova chave no contrato HKDF v1.

## 9. Compatibilidade com cápsulas existentes

As cápsulas criadas antes deste requisito poderão
não possuir parâmetros criptográficos.

A migration não deverá:

- Gerar salts automaticamente.
- Derivar chaves.
- Alterar UUIDs existentes.
- Associar silenciosamente uma MASTER.
- Modificar dados comerciais.

Implementar um procedimento administrativo explícito,
idempotente e restrito a DEV e TEST para cadastrar
os parâmetros das cápsulas existentes.

O procedimento deverá:

1. Localizar a cápsula pelo UUID original.
2. Verificar a elegibilidade da cápsula.
3. Bloquear a operação em caso de compromisso
   comercial ou histórico criptográfico incompatível.
4. Preservar integralmente os dados existentes.
5. Gerar os parâmetros em transação.
6. Registrar a operação administrativa.
7. Retornar os parâmetros existentes em execução
   repetida, sem gerar novo salt.

Garantir segurança em execuções concorrentes.

Não executar esse procedimento automaticamente durante
o startup da aplicação ou em migrations.

## 10. API administrativa

Implementar as seguintes operações utilizando o namespace
administrativo existente para cápsulas.

### 10.1. Consultar parâmetros criptográficos

GET /capsules/:id/crypto/parameters

A rota acima é relativa ao namespace administrativo
versionado já existente.

Retornar os parâmetros públicos associados à cápsula.

A resposta deverá utilizar o formato JSON definido
na seção 11.

Não disponibilizar essa operação na API pública.

### 10.2. Exportar parâmetros criptográficos

GET /capsules/:id/crypto/parameters/export

Exportar um arquivo JSON compatível com o importador
do Capsule Key Manager.

Características:

- Content-Type: application/json
- Codificação UTF-8.
- Sem BOM.
- Content-Disposition: attachment.
- Cache-Control: no-store.
- Nome do arquivo: capsule-<uuid>-g1.json

A exportação não deverá gerar novos parâmetros.

A consulta e a exportação deverão retornar exatamente
os valores históricos persistidos.

Não adicionar qualquer material secreto à resposta.

## 11. Contrato JSON de exportação

Utilizar integralmente o formato RF008 do Capsule
Key Manager.

O documento deverá conter exatamente sete campos:

- format_version
- environment
- master_id
- capsule_uuid
- salt
- crypto_version
- key_generation

Exemplo sintético oficial:

{
  "format_version": 1,
  "environment": "DEV",
  "master_id": "geracao-teste-A",
  "capsule_uuid": "00112233-4455-4677-8899-aabbccddeeff",
  "salt": "202122232425262728292a2b2c2d2e2f303132333435363738393a3b3c3d3e3f",
  "crypto_version": 1,
  "key_generation": 1
}

### 11.1. Regras do formato

- Objeto JSON único.
- UTF-8 sem BOM.
- Tamanho máximo de 4096 bytes.
- UUID v4 da variante RFC.
- UUID em representação canônica minúscula.
- Salt com exatamente 64 caracteres hexadecimais
  minúsculos.
- Preservação dos zeros iniciais do salt.
- Format version como inteiro 1.
- Crypto version como inteiro 1.
- Key generation como inteiro 1.
- Environment conforme os valores permitidos.
- Master ID conforme o contrato RF008.

A ordem dos campos não possui significado.

Não incluir:

- Campos adicionais.
- Nome da cápsula.
- Descrição da cápsula.
- Preço.
- Data de abertura.
- Dados de usuários.
- Dados de depósitos.
- MASTER.
- Capsule Key.
- KEK.
- Nonces.
- Metadados de custódia.
- Informações de armazenamento.

O arquivo deverá ser diretamente importável no
Capsule Key Manager existente, sem edição manual.

Não modificar o formato para antecipar requisitos
futuros de provisionamento de chaves.

## 12. Segurança e permissões

Manter a segregação administrativa implementada
nos requisitos anteriores.

Criar a permissão específica:

capsules.crypto_parameters.read

Associar essa permissão explicitamente aos papéis
administrativos autorizados, seguindo a arquitetura
de autorização existente.

Exigir:

- Sessão administrativa válida.
- MFA administrativo concluído.
- Permissão correspondente.

Não exigir uma nova confirmação de senha e TOTP para
consultar ou exportar esses parâmetros públicos.

O futuro cadastro da Capsule Key será uma operação
sensível distinta e terá requisitos próprios.

### 12.1. Permissões PostgreSQL

Preservar os papéis existentes.

capsule_admin:

- SELECT e INSERT estritamente necessários.
- Sem UPDATE, DELETE ou TRUNCATE.

capsule_public:

- Sem acesso aos parâmetros criptográficos.

capsule_worker:

- Sem acesso aos parâmetros neste requisito.

capsule_provision:

- Sem acesso aos parâmetros neste requisito.

capsule_migrate:

- Responsável pelas migrations e controles
  estruturais autorizados.

Não conceder acesso genérico ou permissões adicionais
para antecipar requisitos futuros.

### 12.2. Respostas HTTP

Seguir o padrão de erros existente:

- 200: consulta ou exportação concluída.
- 401: sessão administrativa inválida ou ausente.
- 403: ausência de autorização.
- 404: cápsula inexistente.
- 409: cápsula existente sem parâmetros criptográficos.
- 503: falha operacional ou configuração criptográfica
  indisponível para uma operação de criação.

Não retornar detalhes internos do PostgreSQL,
configurações privadas ou stack traces.

Não gerar parâmetros automaticamente em operações GET.

## 13. Auditoria

Registrar os eventos administrativos relacionados a:

- Criação inicial dos parâmetros.
- Cadastro de parâmetros em cápsulas existentes.
- Exportação dos parâmetros.
- Falhas relevantes de provisionamento dos parâmetros.

Utilizar a infraestrutura de auditoria existente.

Registrar informações suficientes para identificar
a cápsula, o administrador, a operação, o resultado
e o momento da execução.

Não registrar:

- Salt completo.
- Master ID completo.
- Conteúdo integral do JSON exportado.
- Credenciais administrativas.
- Tokens de sessão.
- Material criptográfico secreto.

A consulta administrativa simples deverá seguir a
política de auditoria já existente, sem criar registros
redundantes desnecessários.

## 14. Integração com Capsule Key Manager

A integração será realizada exclusivamente pelo
contrato JSON RF008.

Fluxo:

1. Administrador cria uma cápsula.
2. Capsule API gera e persiste os parâmetros.
3. Administrador exporta o JSON.
4. Capsule Key Manager offline importa o JSON.
5. O administrador seleciona a MASTER correspondente.
6. Capsule Key Manager deriva a Capsule Key.

A Capsule Key não retornará à Capsule API neste RF.

A etapa de cadastro manual será implementada no RF020.

O Capsule Key Manager não deverá ser modificado
para atender ao RF019.

O Capsule Key Manager não deverá conhecer:

- Contadores de nonces operacionais.
- Limites acumulados por Capsule Key.
- Estado da autoridade de nonces.
- Informações comerciais dos depósitos.
- Estado dos workers criptográficos.

Não adicionar comunicação direta entre os sistemas.

Não adicionar Python como dependência de runtime
da Capsule API.

## 15. Compatibilidade criptográfica

Preservar os vetores oficiais existentes:

- rf002-v1.json
- rf008-parameters-v1.json
- rf010-interop-v1.json

Utilizar os vetores sem modificar seus valores esperados.

Validar:

- Representação binária do UUID.
- Conversão hexadecimal do salt.
- Preservação dos zeros iniciais.
- Receita HKDF-SHA256.
- Contexto binário de 28 bytes.
- Comprimento da Capsule Key.
- Determinismo com parâmetros históricos.
- Compatibilidade do JSON RF008.

Executar os testes exclusivamente com material
criptográfico sintético.

Para parâmetros gerados dinamicamente, comparar a
derivação realizada pelo verificador Ruby independente
com a realizada pelo Capsule Key Manager, utilizando
a mesma MASTER sintética.

Para os vetores oficiais, comparar também os resultados
com os valores esperados das fixtures.

Não utilizar uma MASTER real em testes, variáveis de
ambiente, fixtures, prompts ou registros da aplicação.

### 15.1. Importador oficial

Sempre que o repositório ou a distribuição existente
do Capsule Key Manager estiver disponível, utilizar
o importador oficial:

adapters.capsule_parameters_json.parse_capsule_parameters_json

Validar o JSON efetivamente exportado pela Capsule API.

Não substituir o importador oficial por uma implementação
simulada e declarar a interoperabilidade homologada.

Caso o importador oficial não esteja acessível, executar
os testes contratuais possíveis e registrar a validação
integrada como pendente.

Não modificar o Capsule Key Manager para contornar
eventuais limitações encontradas.

## 16. Disponibilidade comercial

A existência dos parâmetros criptográficos não significa
que a cápsula esteja preparada para comercialização.

Manter:

commercial_available = false

Não alterar as regras existentes de publicação
administrativa ou visibilidade do catálogo.

Não habilitar:

- Pagamentos.
- Comercialização.
- Selagem de depósitos.
- Criptografia de memórias.
- Descriptografia de memórias.
- Abertura antecipada.

Os parâmetros criptográficos representam somente
a preparação inicial da identidade criptográfica
da cápsula.

## 17. Testes obrigatórios

Implementar testes proporcionais ao escopo do RF019,
conforme AGENTS.md.

### 17.1. Criação e persistência

Validar:

- Criação automática dos parâmetros.
- Salt binário de 32 bytes.
- Salts distintos entre cápsulas.
- Criação transacional.
- Rollback em caso de falha.
- Configuração ausente ou inválida.
- Isolamento dos ambientes.
- Rejeição de colisões.
- Constraints PostgreSQL.

### 17.2. Imutabilidade

Validar:

- Tentativa de alteração do UUID.
- Tentativa de alteração do salt.
- Tentativa de alteração do Master ID.
- Tentativa de alteração do ambiente.
- Tentativa de alteração das versões.
- Tentativa de alteração da associação.
- Tentativa de exclusão.
- Preservação dos parâmetros após alterações comerciais.
- Preservação após alteração da configuração de Master ID.

Exercitar as proteções diretamente no PostgreSQL,
utilizando os papéis operacionais reais.

### 17.3. Cápsulas existentes

Validar:

- Cadastro explícito dos parâmetros.
- Idempotência.
- Concorrência.
- Preservação do UUID.
- Preservação dos dados comerciais.
- Rejeição de cápsula inelegível.
- Ausência de alterações em execução repetida.

### 17.4. API administrativa

Validar:

- Consulta autorizada.
- Exportação autorizada.
- Sessão ausente ou inválida.
- MFA não concluído.
- Administrador sem permissão.
- Cápsula inexistente.
- Cápsula sem parâmetros.
- Ausência das rotas na API pública.
- Cabeçalhos HTTP da exportação.
- Ausência de material secreto.
- Estrutura exata do JSON RF008.

### 17.5. Interoperabilidade

Validar:

- Vetores criptográficos oficiais.
- Compatibilidade entre Ruby e Python.
- Importação dos parâmetros exportados.
- Determinismo da derivação.
- Preservação dos parâmetros históricos.
- Compatibilidade com o Key Manager existente.

### 17.6. Auditoria e segregação

Validar:

- Eventos administrativos.
- Ausência dos valores proibidos nos logs.
- Permissões efetivas dos papéis PostgreSQL.
- Ausência de acesso pela API pública.
- Ausência de acesso pelos workers genéricos.

### 17.7. Jornada integrada

Executar em DEV uma jornada real contendo:

1. Autenticação administrativa com MFA.
2. Criação de cápsula sintética.
3. Geração automática dos parâmetros.
4. Consulta dos parâmetros.
5. Exportação do JSON.
6. Importação pelo Capsule Key Manager, quando disponível.
7. Derivação utilizando MASTER exclusivamente sintética.
8. Alteração comercial permitida da cápsula.
9. Nova exportação.
10. Confirmação da identidade dos parâmetros originais.

A indisponibilidade do Key Manager deverá ser registrada
como pendência de homologação integrada, não como teste
executado com sucesso.

### 17.8. Qualidade

Executar os testes direcionados durante a implementação.

Ao concluir:

- Executar a suíte de regressão prevista no AGENTS.md.
- Executar RuboCop.
- Executar Brakeman.
- Validar o contrato OpenAPI administrativo.
- Validar a preservação do contrato público.

Não executar testes especializados sem relação com
o requisito.

Reutilizar imagens e ambientes existentes quando possível.

## 18. Registro de pendências técnicas

Formalizar a pendência RT040, utilizando o mecanismo
existente de acompanhamento técnico.

Caso o identificador já esteja ocupado, utilizar o
próximo identificador disponível sem sobrescrever
ou renumerar registros existentes.

Título:

Otimização do processamento de vídeos no dispositivo
do usuário.

Objetivo:

Priorizar futuramente o processamento de vídeos no
dispositivo do usuário, reduzindo o consumo de CPU,
memória, armazenamento temporário e largura de banda
da infraestrutura da Capsule API.

Escopo futuro:

- Validação preliminar no dispositivo.
- Compressão local quando necessária.
- Remux local quando aplicável.
- Remoção de metadados desnecessários.
- Pré-visualização local.
- Aprovação vinculada ao conteúdo efetivamente enviado.
- Estratégia client-first para a aplicação Web.
- Possibilidade de utilização em futuros aplicativos
  Android e iOS.
- Processamento no servidor como fallback controlado.

Manter a validação independente do conteúdo recebido,
a verificação de integridade e a criptografia autorizada
sob responsabilidade do servidor.

Não confiar exclusivamente nas validações do cliente.

Não recomprimir vídeos já compatíveis sem necessidade.

A definição dos parâmetros finais continuará vinculada
à PD-10 e à homologação do Video Lab.

Não implementar essa otimização no RF019.

Não modificar os fluxos RF015, RF016, RF017 ou RF018
para atender à RT040.

Revisar a pendência durante o desenvolvimento da aplicação
Web e antes da liberação comercial.

## 19. Decisões criptográficas futuras

Registrar a relação deste requisito com as decisões
PD-08, PD-09 e PD-21, sem implementá-las antecipadamente.

### RF020 — Custódia e provisionamento de chaves

Escopo planejado:

- Cadastro manual da Capsule Key.
- Importação manual da Capsule Key.
- Confirmação da associação histórica.
- KEK independente da MASTER.
- Encapsulamento AES-256-KWP.
- Armazenamento protegido no PostgreSQL.
- Controle de acesso aos processos criptográficos.
- Recuperação das Capsule Keys.

O modelo de custódia permanece sujeito à ratificação
dos detalhes operacionais e de segurança da PD-08.

### RF021 — Gerenciamento de nonces

Escopo planejado:

- Nonces sequenciais de 96 bits.
- Contador associado à chave efetiva.
- Reserva atômica.
- Compartilhamento da sequência entre vídeos e mensagens.
- Prevenção de reutilização.
- Persistência independente do rollback principal.
- Controle de orçamento criptográfico.
- Recuperação segura após falhas e restaurações.

Os novos limites propostos para dimensionamento são:

- Até 2^26 reservas de nonces por chave.
- Até 2^45 blocos autenticados acumulados.
- Orçamento teórico de 512 TiB por chave.

Esses valores permanecem condicionados à validação
criptográfica e à homologação de produção.

Não criar configurações operacionais ou mecanismos
de aplicação desses limites no RF019.

O Capsule Key Manager não participará da autoridade
operacional dos nonces.

### PD-21 — Recuperação de desastre

Os parâmetros criptográficos históricos deverão fazer
parte dos procedimentos futuros de recuperação.

A recuperação deverá preservar:

- UUID.
- Salt.
- Master ID.
- Environment.
- Crypto version.
- Key generation.

A perda dos parâmetros históricos poderá comprometer
a recuperação determinística da Capsule Key.

Não implementar o DR Kit completo neste requisito.

## 20. Fora do escopo

Não implementar:

- Geração da MASTER.
- Derivação operacional de Capsule Keys.
- Cadastro da Capsule Key.
- Importação de arquivos secretos.
- Geração da KEK.
- Armazenamento da KEK.
- Encapsulamento AES-256-KWP.
- Cofre de chaves operacionais.
- Rotação de chaves.
- Contadores de nonces.
- Autoridade externa de nonces.
- Orçamento criptográfico operacional.
- Criptografia AES-256-GCM.
- Descriptografia de memórias.
- Criptografia de mensagens.
- Replicação de memórias criptografadas.
- Integração com KMS, OpenBao ou HSM.
- Processamento de vídeo no dispositivo.
- Alterações no Capsule Key Manager.
- Alterações na infraestrutura de produção.

Não adicionar novos serviços ou dependências de runtime
sem necessidade direta para o requisito.

## 21. Documentação

Atualizar a documentação afetada pela implementação:

- Documentação do banco de dados.
- Contrato OpenAPI administrativo.
- Documentação dos endpoints administrativos.
- Documentação de permissões PostgreSQL.
- Documentação da integração criptográfica.
- Histórico de decisões arquiteturais, quando necessário.
- Registro de pendências técnicas.
- Changelog.
- Versão da aplicação.

Preservar os contratos criptográficos existentes.

Não modificar os vetores oficiais.

Não declarar as decisões PD-08, PD-09 e PD-21
integralmente resolvidas por este requisito.

Não registrar funcionalidades futuras como implementadas.

## 22. Critérios de aceitação

O RF019 será considerado concluído em DEV quando:

- Cada nova cápsula possuir seus parâmetros criptográficos.
- A criação da cápsula e dos parâmetros for atômica.
- Os salts forem independentes e criptograficamente seguros.
- Os parâmetros forem imutáveis.
- O UUID da cápsula estiver protegido.
- A RT001 estiver resolvida e documentada.
- Os papéis PostgreSQL respeitarem a segregação definida.
- As cápsulas existentes puderem receber parâmetros por
  procedimento explícito e idempotente.
- A administração puder consultar os parâmetros.
- A administração puder exportar o JSON RF008.
- A compatibilidade contratual estiver comprovada.
- Nenhuma chave secreta entrar no fluxo da Capsule API.
- A disponibilidade comercial permanecer desabilitada.
- A RT040 estiver formalmente registrada.
- Os testes aplicáveis forem concluídos com sucesso.
- A documentação estiver atualizada.

A homologação completa da interoperabilidade dependerá
da execução com o importador oficial do Key Manager.

Caso essa execução não seja possível, registrar a
pendência de forma explícita no relatório final.

A conclusão em DEV não representa homologação
criptográfica para STAGING ou PROD.

## 23. Relatório final

Ao concluir, apresentar um relatório contendo:

- Resumo da implementação.
- Arquivos criados e modificados.
- Migration implementada.
- Estrutura da tabela.
- Constraints e proteção de imutabilidade.
- Permissões PostgreSQL.
- Endpoints disponibilizados.
- Exemplo do JSON efetivamente exportado.
- Testes executados e resultados.
- Resultado dos testes de interoperabilidade.
- Evidências da jornada administrativa integrada.
- Resultado das ferramentas de qualidade.
- Situação da RT001.
- Registro da RT040.
- Pendências e riscos encontrados.
- Alterações realizadas na documentação.
- Versão final da aplicação.
- Versão final do OpenAPI administrativo.

Distinguir claramente testes executados, verificações
não realizadas e funcionalidades futuras.

Não implementar requisitos posteriores.