# RF013 — Catálogo público de cápsulas

## 1. Identificação

- Projeto: Capsule API
- Requisito: RF013
- Dependências: RF003, RF010, RF011 e RF012
- Versão de referência: 0.13.0
- Ambiente: DEV/test

## 2. Objetivo

Disponibilizar um catálogo público de cápsulas para
consumo pelo futuro frontend Capsule Web.

Permitir consulta de informações comerciais e imagens
de capa sem exigir autenticação do visitante.

Preservar o isolamento administrativo, a privacidade
dos clientes e a separação entre publicação,
visibilidade pública e disponibilidade comercial.

## 3. Referências

Seguir o AGENTS.md e consultar:

- docs/project/BUSINESS_RULES.md.
- docs/project/PROJECT_SPECIFICATION.md.
- docs/project/ARCHITECTURE.md.
- docs/project/SECURITY.md.
- docs/project/PENDING_DECISIONS.md.
- docs/project/HOMOLOGATION_PLAN.md.
- docs/project/TECHNICAL_REVIEW_BACKLOG.md.
- docs/database/POSTGRESQL_ACCESS.md.
- Relatórios RF003, RF010, RF011 e RF012.
- ADR de publicação e gerenciamento de capas.

Observar especialmente RN-001 a RN-005, RN-011,
RN-023, RN-026 e RN-029.

Respeitar as decisões aprovadas da PD-18.

Preservar PD-14 e PD-19.

Utilizar as skills database-documentation e
api-documentation.

## 4. Requisitos funcionais

### 4.1 Consulta pública

Permitir que visitantes autenticados ou não
autenticados consultem o catálogo de cápsulas.

Não exigir cadastro, senha, MFA, sessão ou
comprovação de maioridade para simples consulta.

Disponibilizar exclusivamente operações de leitura.

A consulta pública não deverá criar sessões,
alterar registros cadastrais ou iniciar depósitos.

### 4.2 Visibilidade

Disponibilizar cápsulas nos estados:

- published.
- suspended.

Não disponibilizar cápsulas em draft.

Cápsulas que retornarem para draft deverão deixar
de estar disponíveis nas novas consultas públicas.

A consulta direta por UUID não poderá contornar
as regras de visibilidade.

Utilizar resposta 404 para cápsulas inexistentes
ou não autorizadas para exposição pública.

Não revelar se uma cápsula oculta existe.

Os estados sales_closed, opened e closed ainda
não estão implementados.

Não antecipar seu comportamento público neste RF.

### 4.3 Informações públicas

Disponibilizar somente os campos autorizados:

- UUID público da cápsula.
- Nome.
- Descrição.
- Referência HTTP da imagem de capa.
- Preço por depósito em centavos.
- Moeda.
- Data de abertura.
- Última data civil de participação.
- Estado público da cápsula.
- Indicador de elegibilidade temporal.
- Indicador de disponibilidade comercial.

Utilizar representação explícita dos campos.

Não serializar integralmente o model administrativo.

Não disponibilizar:

- UUID do administrador responsável.
- Identidades administrativas.
- Registros de auditoria.
- Motivos internos de suspensão.
- Identificadores internos dos objetos S3.
- Nomes de buckets.
- Credenciais ou endpoints internos.
- Chaves criptográficas.
- Lock_version administrativo.
- Dados de clientes.
- Conteúdo das memórias.
- Diagnósticos internos de infraestrutura.

Tratar nome e descrição como conteúdo textual,
sem interpretar HTML fornecido pela administração.

### 4.4 Listagem

Permitir:

- Paginação.
- Pesquisa literal pelo nome.
- Filtro por data ou intervalo de abertura.
- Ordenação por campos explicitamente permitidos.

Adotar como referência inicial:

- Página padrão: 25 registros.
- Máximo: 100 registros.
- Ordenação padrão: abertura crescente.
- UUID como critério de desempate.

Validar parâmetros, limites e intervalos.

Não aceitar expressões arbitrárias de ordenação
ou fragmentos SQL fornecidos pelo cliente.

Evitar consultas ilimitadas e carregamento
desnecessário das imagens binárias.

Não introduzir motores externos de busca.

### 4.5 Consulta individual

Permitir consultar uma cápsula visível
utilizando seu UUID.

Aplicar as mesmas regras de visibilidade,
privacidade e representação da listagem.

Não disponibilizar operações administrativas
através deste contrato.

### 4.6 Prazo de participação

Reutilizar as regras temporais do RF012.

A última data civil de participação será:

    opening_date - 2 dias

Considerar America/Sao_Paulo.

Distinguir:

- Prazo civil disponível.
- Prazo civil encerrado.
- Estado administrativo da cápsula.
- Disponibilidade comercial efetiva.

Uma cápsula publicada poderá continuar visível
quando sua janela de participação tiver terminado,
sem estar disponível para novas participações.

Não definir o horário exato de corte ou
o instante definitivo de abertura.

Preservar PD-14.

### 4.7 Disponibilidade comercial

Disponibilizar um indicador explícito,
por exemplo:

    commercial_available: false

Neste RF, a disponibilidade comercial deverá
permanecer false para todas as cápsulas.

Não utilizar published como condição suficiente
para permitir depósitos ou pagamentos.

Cápsulas suspensas deverão permanecer visíveis,
com novas participações indisponíveis.

Não expor detalhes internos sobre chaves,
fornecedores, infraestrutura ou homologação.

A representação pública dos motivos de
indisponibilidade deverá utilizar somente
categorias comerciais não sensíveis.

Não implementar checkout ou reservas.

### 4.8 Quantidade agregada de memórias

Preservar a decisão aprovada da RN-029.

O catálogo deverá futuramente apresentar a
quantidade agregada de memórias por cápsula.

Como os depósitos ainda não existem:

- Não criar contadores fictícios.
- Não simular depósitos.
- Não apresentar zero como contagem efetivamente
  apurada de uma funcionalidade inexistente.
- Não expor informações individuais.

Documentar a integração futura e manter
a definição precisa da contagem para
os RFs de depósitos e selagem.

## 5. Requisitos técnicos

### 5.1 PostgreSQL

Disponibilizar acesso estritamente de leitura
às informações públicas necessárias.

Preferir uma projeção controlada no PostgreSQL,
como uma VIEW com:

- Colunas públicas explicitamente selecionadas.
- Restrição aos estados visíveis.
- Referência à capa atualmente associada.
- Ausência de informações administrativas.

O Codex poderá utilizar mecanismo equivalente,
desde que preserve a fronteira de segurança
também no nível do banco.

Não conceder acesso irrestrito à tabela capsules
para capsule_public.

Não permitir acesso a tabelas privadas através
da projeção pública.

Não conceder INSERT, UPDATE ou DELETE sobre
a projeção ou os registros administrativos.

Caso seja utilizada VIEW, revisar:

- Proprietário.
- Contexto de execução.
- Permissões efetivas.
- Capacidade de atualização.
- Exposição indireta de informações privadas.

Não utilizar funções privilegiadas genéricas.

Atualizar somente os grants necessários.

Preservar as demais permissões do RF010.

Atualizar POSTGRESQL_ACCESS.md.

### 5.2 Disponibilização das capas

Disponibilizar a imagem de capa através
de endpoint público controlado.

Resolver a imagem pelo UUID da cápsula
e pela referência atualmente autorizada.

Revalidar a visibilidade antes de permitir
a recuperação do objeto.

Não aceitar caminhos arbitrários, chaves S3
ou nomes de buckets fornecidos pelo visitante.

Não disponibilizar diretamente o endpoint
interno do SeaweedFS.

Utilizar a abstração de storage do RF003
e os metadados produzidos no RF012.

Entregar somente a imagem normalizada
e autorizada para apresentação pública.

Preservar:

- Tipo de conteúdo validado.
- Limites de tamanho.
- Referência consistente com a capa vigente.
- Tratamento seguro de arquivos indisponíveis.

Não decodificar ou processar novamente
a imagem a cada consulta pública.

Não recuperar imagens antigas, aposentadas
ou pendentes de reconciliação.

### 5.3 Credencial S3 de leitura pública

Criar uma identidade S3 dedicada exclusivamente
à leitura de imagens comerciais.

Limitar seu acesso ao bucket de capas.

Não reutilizar a credencial administrativa
de escrita das capas.

A nova credencial não deverá permitir:

- Upload.
- Sobrescrita.
- Exclusão.
- Administração de buckets.
- Acesso aos objetos privados de clientes.

Conceder somente as operações necessárias
à recuperação da imagem.

Verificar as permissões efetivas do SeaweedFS.

Não presumir que uma política nominal
equivale ao isolamento efetivo.

Não alterar as credenciais dos storages
de memórias sem necessidade.

### 5.4 Cache e consistência

Não introduzir Redis ou outro serviço de cache.

Utilizar mecanismos HTTP convencionais,
quando necessários, como ETag e revalidação.

Garantir que:

- Alterações de capa não retornem indefinidamente
  a versão anterior.
- Cápsulas em draft não sejam disponibilizadas
  em novas consultas ao servidor.
- Respostas antigas não autorizem comercialização.
- A disponibilidade comercial seja reavaliada
  no futuro fluxo de compra.

Adotar inicialmente política conservadora
de cache para os metadados e capas.

Não introduzir cache prolongado que comprometa
a atualização da visibilidade.

Documentar que conteúdo já entregue a um
visitante não pode ser revogado retroativamente.

### 5.5 Falhas de storage

A indisponibilidade do storage de capas
não deverá provocar falha de toda a listagem.

Manter a consulta dos metadados disponíveis
quando tecnicamente possível.

O endpoint de imagem deverá tratar
indisponibilidade e falhas de integridade
conforme os contratos de erro existentes.

Não apresentar uma imagem corrompida
como recuperação bem-sucedida.

Não alterar automaticamente o estado
da cápsula em caso de falha temporária.

Não implementar redundância automática
de capas neste RF.

### 5.6 Proteção da API pública

Aplicar os mecanismos pertinentes de:

- Validação de entrada.
- Limites de paginação e tamanho de resposta.
- Proteção contra abuso de consultas e imagens.
- Rate limiting proporcional ao recurso.
- CORS conforme o contrato público.
- Tratamento seguro de erros.
- Privacidade e filtragem de logs.

Reutilizar os mecanismos existentes
quando apropriado.

Não utilizar as cotas de login, recuperação
ou MFA para contabilizar consultas do catálogo.

Não introduzir novas dependências ou
infraestrutura sem justificativa técnica.

Documentar limites operacionais DEV e
eventuais necessidades de proteção de borda.

### 5.7 Contratos HTTP

Implementar os endpoints públicos de referência:

    GET /api/v1/capsules
    GET /api/v1/capsules/:id
    GET /api/v1/capsules/:id/cover

Manter consistência com as convenções
existentes da Capsule API.

Documentar no OpenAPI público:

- Estrutura das respostas.
- Paginação.
- Filtros.
- Ordenação.
- Estados visíveis.
- Datas civis.
- Valores monetários.
- Disponibilidade comercial.
- Resposta binária de imagem.
- Erros aplicáveis.

Não registrar essas rotas no perfil
administrativo sem necessidade explícita.

Preservar os endpoints administrativos
implementados no RF011 e RF012.

## 6. Fora do escopo

Não implementar:

- Frontend Capsule Web.
- Design visual do catálogo.
- Cadastro de cápsulas pela API pública.
- Depósitos individuais.
- Contadores fictícios de memórias.
- Upload de vídeos.
- Pagamentos.
- Checkout.
- Reservas comerciais.
- Notificações.
- CDN.
- Redis.
- Busca externa.
- Abertura automática de cápsulas.
- Criptografia de memórias.
- Redundância automática das capas.
- Limpeza física de objetos antigos.

Não alterar a política definitiva de
publicação aprovada na PD-18.

Não resolver unilateralmente PD-14 ou PD-19.

## 7. Testes e critérios de aceitação

Seguir a estratégia de testes do AGENTS.md.

Implementar testes unitários e automatizados
pertinentes às funcionalidades introduzidas.

Validar especialmente:

- Consulta pública sem autenticação.
- Listagem e consulta individual.
- Visibilidade de published e suspended.
- Ausência de exposição de draft.
- Retorno para draft e perda de visibilidade.
- Paginação, pesquisa, filtros e ordenação.
- Limites e entradas inválidas.
- Ausência de campos administrativos.
- Prazo civil de participação.
- Disponibilidade comercial sempre bloqueada.
- Recuperação da capa vigente.
- Substituição da capa.
- Falhas e indisponibilidade do storage.
- Ausência de acesso a objetos arbitrários.
- Separação das credenciais S3.

Validar as permissões reais de capsule_public
sobre a nova projeção de leitura.

Comprovar que a credencial pública não consegue
alterar cápsulas, consultar campos privados ou
contornar a restrição de visibilidade.

Executar integração direcionada com SeaweedFS real
para comprovar que a nova credencial:

- Recupera imagens autorizadas.
- Não escreve ou sobrescreve imagens.
- Não exclui imagens.
- Não acessa o bucket de objetos privados.

Comprovar a operação dos endpoints com o perfil
público e as credenciais operacionais reais.

Não repetir a jornada completa de provisionamento
administrativo e MFA quando fixtures adequadas
forem suficientes para preparar os dados.

Validar as migrations e grants afetados,
caso introduzidos.

Executar a regressão padrão após estabilizar
a implementação e as validações operacionais.

Executar verificações de qualidade, segurança
e contratos pertinentes.

Preservar as verificações obrigatórias da CI.

Não repetir testes completos de storage,
interoperabilidade criptográfica, recuperação
de desastres ou múltiplas réplicas sem
impacto técnico identificado.

Critérios de aceitação:

- [ ] Catálogo público funcional.
- [ ] Consulta sem autenticação disponível.
- [ ] Cápsulas em rascunho não são expostas.
- [ ] Cápsulas suspensas aparecem indisponíveis.
- [ ] Apenas campos comerciais autorizados são expostos.
- [ ] Pesquisa, paginação e filtros funcionais.
- [ ] Capas recuperadas de forma segura.
- [ ] Credencial S3 pública exclusivamente de leitura.
- [ ] PostgreSQL preserva a separação de privilégios.
- [ ] Falhas de imagens não derrubam todo o catálogo.
- [ ] Nenhuma comercialização real habilitada.
- [ ] Testes pertinentes e regressão aprovados.
- [ ] RuboCop global sem infrações.
- [ ] Documentação sincronizada.

## 8. Documentação e relatório

Atualizar a documentação pertinente:

- OpenAPI público.
- Documentação do banco.
- Matriz de permissões PostgreSQL.
- Operação DEV.
- README.
- CHANGELOG.
- HOMOLOGATION_PLAN.md.
- TECHNICAL_REVIEW_BACKLOG.md.

Adicionar evidências DEV do RF013 ao marco H03.

Não declarar H03 completamente homologado.

Preservar RT-035 como resolvida.

Preservar as revisões pendentes, especialmente:

- RT-023: recuperação das chaves TOTP.
- RT-032: limite monetário e interoperabilidade.
- RT-033: coordenação entre compromissos
  comerciais e alterações das cápsulas.
- Disponibilidade e redundância das capas.
- Reconciliação e limpeza de objetos.
- Segurança dos componentes nativos.

Registrar novas revisões somente quando
necessárias e sem duplicidades.

Como RT-032 permanece pendente, documentar
a limitação atual da representação monetária
para futuros consumidores JavaScript.

Não alterar o contrato monetário neste RF,
nem declarar sua integração com frontend
definitivamente homologada.

Criar:

    docs/rf/RF013.md

Apresentar resumo da implementação,
decisões técnicas, alterações, permissões,
testes executados, resultados, limitações
e checklist de aceitação.

Não declarar testes não executados como aprovados.

Não iniciar automaticamente o RF014.