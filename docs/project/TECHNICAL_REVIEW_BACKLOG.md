# Backlog de revisão técnica

Os itens registram trabalho de revisão. As decisões oficiais continuam no [índice de pendências](PENDING_DECISIONS.md). Cada revisão deve registrar sua evidência de resolução quando concluída.

| ID | Revisão | Origem | Risco ou limitação | Momento | Estado | Evidência |
| --- | --- | --- | --- | --- | --- | --- |
| RT-001 | Imutabilidade dos UUIDs no PostgreSQL | [RF004](../rf/RF004.md) | O RF019 instala um gatilho que rejeita a troca de `capsules.id`, inclusive em registros legados, e preserva a referência criptográfica com FK restritiva. A proteção aos UUIDs dos demais domínios segue no escopo dos respectivos requisitos. | Integração criptográfica DEV/TEST | Resolvida para cápsulas | [RF019](../rf/RF019.md) |
| RT-002 | Limite técnico de 64 MiB por objeto | [RF003](../rf/RF003.md) | O limite pode divergir do tamanho real dos envelopes de mídia. | Após Video Lab | Pendente | — |
| RT-003 | Proteção contra sobrescrita de objetos selados | [RF003](../rf/RF003.md) | A interface de storage admite sobrescrita da mesma chave. | Preservação | Pendente | — |
| RT-004 | Reconciliação de gravações S3 incertas | [RF003](../rf/RF003.md) | Uma falha de resposta pode ocultar uma gravação efetivada. | Redundância | Pendente | — |
| RT-005 | Limpeza de arquivos temporários após falhas abruptas | [RF003](../rf/RF003.md) | Encerramento abrupto pode deixar temporários até a manutenção. | Processamento de mídia | Pendente | — |
| RT-006 | Capacidade computacional do BCrypt | [RF005](../rf/RF005.md) | Custo e saturação dos processos exigem medição específica. | Homologação de desempenho | Pendente | — |
| RT-007 | Senhas comuns ou comprometidas | [RF005](../rf/RF005.md) | A política inicial não verifica listas de senhas comprometidas. | Homologação de segurança | Pendente | — |
| RT-008 | Rate limiting e fronteiras das janelas fixas | [RF005](../rf/RF005.md) | Uma fronteira de janela admite rajadas e bloqueio induzido. | Antes da exposição pública | Pendente | — |
| RT-009 | Reservas abandonadas ou abusivas de e-mails | [RF006](../rf/RF006.md) | Reservas pendentes podem impedir uso legítimo do endereço. | Antes do cadastro público | Pendente | — |
| RT-010 | Segregação de credenciais PostgreSQL | RF005, RF010 | Papéis DEV separados por serviço, com grants listados. Para cada nova operação, testar o fluxo com a credencial operacional não privilegiada e confirmar a negação nos demais papéis afetados. | Homologação de produção | Validado em DEV, produção pendente | [RF010](../rf/RF010.md), [RF011](../rf/RF011.md) e [matriz](../database/POSTGRESQL_ACCESS.md) |
| RT-011 | Locks durante chamadas de comunicação | [RF007](../rf/RF007.md) | Operações externas lentas poderiam prolongar transações. | Integração de fornecedores | Pendente | — |
| RT-012 | Idempotência e resultados incertos de envio | [RF007](../rf/RF007.md), RF008 | Um provedor real pode entregar sem confirmar e produzir duplicatas em nova tentativa. | Integração de fornecedores | Pendente | — |
| RT-013 | Rotação de chaves HMAC e cargas cifradas | [RF007](../rf/RF007.md) | Rotação simples invalida desafios e altera cotas quando a chave de rate limiting muda. | Gestão de segredos | Pendente | — |
| RT-014 | Compatibilidade de versões e rollback | [RF007](../rf/RF007.md), RF008 | Versões antigas podem desconhecer estados ou o lock da credencial. | Homologação de implantação | Pendente | — |
| RT-015 | Privacidade dos logs Rails e PostgreSQL | [RF006](../rf/RF006.md) | A configuração externa precisa preservar filtros e a minimização de logs. | Homologação de infraestrutura | Pendente | — |
| RT-016 | Divergência documental da PD-21 | [RF004](../rf/RF004.md) | Referência à PD-21 regularizada no índice oficial. O procedimento e a validação de recuperação seguem na PD-21. | Antes da recuperação criptográfica | Referência regularizada | [PD-21](PENDING_DECISIONS.md) |
| RT-017 | Auditoria das imagens Docker | — | Bundler Audit cobre gems. Imagens, camadas de sistema e binários nativos, incluindo o ImageMagick, também precisam de verificação. | Homologação de segurança | Pendente | — |
| RT-018 | Validação hospedada do GitHub Actions | [RF001](../rf/RF001.md) | A execução local não comprova o comportamento do runner hospedado. | Próximo marco de integração | Pendente | — |
| RT-019 | Carga e alta disponibilidade | [RF001](../rf/RF001.md) | Ensaios funcionais entre processos não medem capacidade ou tolerância a falhas físicas. | Homologação | Pendente | — |
| RT-020 | Testes abrangentes de segurança | — | Os ensaios por RF cobrem os riscos das mudanças locais. | Antes da produção | Pendente | — |
| RT-021 | Resistência residual à enumeração e abuso na recuperação | RF008 | A abertura é uniforme. O processamento do desafio real pode ter diferenças de tempo e cotas podem ser consumidas por terceiros. | Antes da exposição pública | Pendente | — |
| RT-022 | Prova de MFA na emissão do código pessoal e elegibilidade de redefinição | RF008 | A política atual conhece sessão, senha e e-mail. O contrato precisa integrar a política de MFA assim que ela existir. | RF009 | Tratado no escopo DEV | Prova TOTP para emissão e preservação do MFA na redefinição. [RF009](../rf/RF009.md) |

A compatibilidade de implantação do MFA usa a revisão RT-014. A seguir, revisões específicas do RF009.

| ID | Revisão | Origem | Risco ou limitação | Momento | Estado | Evidência |
| --- | --- | --- | --- | --- | --- | --- |
| RT-023 | Perda, backup, restauração e rotação das chaves TOTP públicas e administrativas | RF009, RF010 | Crítico e obrigatório antes da homologação de produção. Perder as chaves interrompe o acesso legítimo. | Ensaio real de recuperação de desastre | Pendente | — |
| RT-024 | Sincronização e monitoramento do relógio | RF009 | Desvio de relógio afeta aceitação e disponibilidade do TOTP. | Homologação de infraestrutura | Pendente | — |
| RT-025 | Recuperação excepcional de MFA | RF009 | Perder dispositivo e códigos interrompe o acesso. | Decisão PD-16 | Pendente | — |
| RT-026 | Autenticação resistente a phishing | RF009 | TOTP e códigos podem ser capturados em páginas falsas. | Homologação de segurança | Pendente | — |
| RT-027 | Provisionamento administrativo | RF009, RF010 | O primeiro acesso e o isolamento estão implementados em DEV. | Homologação de produção | Validado em DEV, produção pendente | [Guia](../operations/ADMINISTRATION_DEV.md) |

### Condição de encerramento de RT-023

Comprovar, em recuperação de desastre após perda completa da infraestrutura, restauração de chaves e credenciais TOTP a partir de backups seguros, cifrados e redundantes. Verificar controle de acesso, rotação e preservação das credenciais existentes e dos estados de consumo. Manter as chaves independentes de MASTER e Capsule Keys e demonstrar autenticação legítima com MFA administrativo obrigatório. Qualquer recuperação excepcional exige procedimento aprovado sujeito à PD-16.

RT-014 também cobre compatibilidade no rollout do RF010 e do RF011. RT-025 inclui perda de todos os fatores e continuidade quando administradores ficam indisponíveis.

| ID | Revisão | Origem | Risco ou limitação | Momento | Estado | Evidência |
| --- | --- | --- | --- | --- | --- | --- |
| RT-028 | Auditoria externa e proteção adicional de integridade | RF010 | A autoridade do PostgreSQL ainda pode alterar o histórico. | Homologação de segurança | Pendente | — |
| RT-029 | Homologação das redes privadas, VPN e firewall | RF010 | Isolamento Compose precisa de validação na infraestrutura privada. | PD-12 e homologação de infraestrutura | Pendente | — |
| RT-030 | Rotação das credenciais PostgreSQL por serviço | RF010 | Rotação exige coordenação das réplicas e dos processos operacionais. | Homologação de infraestrutura | Pendente | — |
| RT-031 | Smoke S3 após segregação de redes e credenciais | RF010, RF011 | As alterações de rede podiam interromper o acesso de um processo operacional aos endpoints DEV. | RF011 DEV | Validado em DEV | O perfil público operacional usou os dois storages SeaweedFS para verificar conexão, gravar, ler e conferir o SHA-256 de conteúdo sintético. [RF011](../rf/RF011.md) |
| RT-032 | Limite monetário e interoperabilidade | RF012 | **Prioridade alta.** Definir máximo operacional, precisão PostgreSQL/Rails/JavaScript, representação JSON, limites dos provedores, validação consistente e testes de fronteira. O catálogo RF013 mantém int64 e documenta a interoperabilidade pendente. | Antes de pagamentos e do frontend dependente | Pendente | [RF012](../rf/RF012.md) |
| RT-033 | Coordenação de abertura e compromissos comerciais | RF012, RF014, RF018 | A criação de rascunho já disputa a mesma linha PostgreSQL com a edição. Antes da habilitação comercial, integrar nessa transação a confirmação de pagamentos, os pagamentos em trânsito ou em conciliação e as guardas de alteração de data, retorno a rascunho, revogação da aprovação e substituição do vídeo. | Antes de depósitos e pagamentos reais | Pendente | [ADR-011](../adr/ADR-011-publicacao-e-capas.md) · [RF014](../rf/RF014.md) |
| RT-034 | Política de armazenamento e disponibilidade das capas | RF012 | A entrega DEV usa arquivos estáticos e dispensou a reconciliação de estados de S3. Permanecem a definição de distribuição entre hosts e a política de retenção de versões públicas e cópias legadas. | H03, PD-01 e PD-12 | Pendente | [ADR-011](../adr/ADR-011-publicacao-e-capas.md) |
| RT-035 | Espaçamento RuboCop em scripts de interoperabilidade | RF011, RF012 | Corrigidas 30 ocorrências de `Layout/SpaceInsideArrayLiteralBrackets` em 15 literais de array. A revisão do diff e a comparação de tokens e árvores sintáticas confirmaram equivalência. | Revisão técnica de qualidade | Resolvido | RuboCop nos três verificadores e global com zero infrações em 159 arquivos. Verificadores RF002, RF007 e RF010 aprovados com os vetores oficiais. [Procedimento de execução](../../tests/README.md) · [Registro histórico](../rf/RF011.md) |
| RT-036 | Proteção de borda e capacidade do catálogo | RF013 | Validar cotas por origem de tráfego, proxy confiável, custo de consultas, busca literal e capacidade da entrega estática. O Rails deixou de processar as imagens públicas. | H03 e homologação de infraestrutura | Pendente | [Catálogo DEV](../operations/CATALOG_DEV.md) |
| RT-037 | Limpeza automática de vídeos temporários | RF015, RF016, RF017, RF018 | **Prioridade alta.** Usar Solid Queue e lotes pequenos para o prazo de 24 horas. Tratar originais, resultados, aprovações, descartes pendentes, retries e objetos órfãos, proteger pagamentos confirmados, em trânsito ou em conciliação e excluir memórias seladas do escopo da rotina. | Antes da habilitação comercial | Pendente | — |
| RT-038 | Homologação de limites de FFmpeg, FFprobe e workers de vídeo | RF016, RF017, RF018 | Medir CPU, memória, concorrência, disco, duração de processamento e taxa de análise com a matriz de formatos do Video Lab e a infraestrutura de homologação. Revisar privacidade de metadados incorporados, licenças FFmpeg/libx264 e compatibilidade do kernel com o sandbox. | Antes da habilitação comercial, em conjunto com PD-10 | Pendente | — |
| RT-039 | Homologação da reprodução privada | RF018 | Medir conexões simultâneas, threads Puma, largura de banda, clientes lentos, desconexões, timeouts, pico de memória e impacto sobre outras rotas. | Antes da habilitação comercial | Pendente | [RF018](../rf/RF018.md) |
| RT-040 | Otimização do processamento de vídeos no dispositivo do usuário | RF019 | Priorizar validação preliminar, compressão quando necessária, remux quando aplicável, remoção de metadados e pré-visualização no dispositivo. Vincular a aprovação ao conteúdo efetivamente enviado. Adotar abordagem client-first na Web, avaliar Android e iOS e manter processamento no servidor como fallback controlado. O servidor valida conteúdo e integridade independentemente do cliente e executa a criptografia autorizada. Evitar recomprimir conteúdo compatível. Medir CPU, memória, armazenamento temporário e largura de banda. | Desenvolvimento da Web e antes da liberação comercial | Pendente | PD-10 e homologação do Video Lab |

## Custódia e homologação integrada

| ID | Tema | Origem | Revisão necessária | Marco | Estado | Referência |
| --- | --- | --- | --- | --- | --- | --- |
| RT-041 | Auditoria abrangente da aplicação | RF020 | Auditar a jornada integrada de custódia, nonces, criptografia, replicação, integridade, falhas e recuperação, segregação e preservação das regras comerciais. Cobrir também autenticação e recuperação de contas, fronteira administrativa, grants PostgreSQL, pagamentos, abertura, backup e restauração, concorrência, disponibilidade e privacidade. | Homologação integrada e antes de produção | Pendente | [Plano](HOMOLOGATION_PLAN.md) |
| RT-042 | Confirmação inicial independente de Capsule Keys | RF020 | Comprovar a derivação pela MASTER offline correspondente e auditar a confirmação independente. Definir correção segura de chave provisionada incorretamente. | Antes de qualquer criptografia real | Bloqueante | [Custódia](../crypto/CAPSULE_KEY_CUSTODY.md) |

## Nonces e orçamento

| ID | Tema | Origem | Revisão necessária | Marco | Estado | Referência |
| --- | --- | --- | --- | --- | --- | --- |
| RT-043 | Orçamento criptográfico definitivo | RF021 | Fundamentar limites AES-GCM com volume autenticado acumulado, operações, autenticações inválidas, duração, risco agregado entre cápsulas, margem operacional e política de esgotamento. 512 TiB e 2^26 reservas são candidatos de DEV e TEST. | Antes de criptografia real | Bloqueante | PD-09 |
| RT-044 | Durabilidade e fencing da autoridade | RF021 | Validar armazenamento físico e perda do host. Excluir escritores obsoletos e reservas antigas mantidas em memória, impedir autoridades simultâneas, proteger checkpoint externo independente e validar quedas de rede e reinícios. Comprovar que comandos Docker de DEV e TEST não recriam dependências do outro ambiente. | Antes de criptografia real | Bloqueante | ADR-014 |
| RT-045 | Recuperação de desastre da autoridade | RF021 | Homologar perda física do servidor ou volume, restauração e PITR, preservação de contadores e identidades mesmo para reservas sem envelope, recuperação de arquivos secretos e reconciliação com PostgreSQL principal. Bloquear continuidade incerta, validar o checkpoint externo e retomar conectividade sem reiniciar. | Antes de criptografia real | Bloqueante | PD-21, RT-016 |
| RT-046 | Orçamento de compromissos comerciais | RF021 | Dimensionar capacidade antes de aceitar pagamentos, orçamento para vídeos e mensagens e margem para retries. Considerar compromissos pendentes, restrição de novas vendas e capacidade reservada para depósitos pagos. | Pagamentos e selagem | Pendente | RF021 |
| RT-047 | Carga da autoridade | RF021 | Medir latência de reserva, throughput, contenção por chave, concorrência entre cápsulas, carga prolongada, falhas de rede e impacto da durabilidade na capacidade em infraestrutura de produção. | Homologação de infraestrutura | Pendente | Plano de homologação |

## Envelopes e selagem

| ID | Tema | Origem | Revisão necessária | Marco | Estado | Referência |
| --- | --- | --- | --- | --- | --- | --- |
| RT-048 | Publicação definitiva e reconciliação | RF022 | RF023 registra candidatos e confirma duas cópias. RF024 verifica e recupera em DEV nos dois sentidos e mantém o histórico corretivo. Permanecem reconciliação em escala, recuperação após perda física, imutabilidade física, limpeza segura e coordenação com selagem e exclusão definitiva. | RF023, RF024 e homologação de produção | Parcial em DEV e TEST | [Evidências RF024](../rf/RF024.md) |
| RT-049 | Vínculo entre revisão, criptografia e selagem | RF022 | Vincular a mensagem privada comercial e condicionar a selagem ao pagamento e à redundância verificada. Preservar vínculo histórico e elegibilidade da revisão revalidados no RF023. | RF023 e selagem | Bloqueante antes de selagem real | RN-008 e RN-010 |
| RT-050 | Descriptografia operacional autenticada | RF022 | Especificar a descriptografia autorizada e a liberação após autenticação integral, com validação de titular, estado e data e limites de recursos. | Abertura e recuperação | Bloqueante antes de liberar memórias reais | [Validação](../crypto/CRYPTO_VALIDATION.md) |
| RT-051 | Capacidade do processamento criptográfico | RF022 | Medir CPU, memória com tamanhos variados, throughput, espaço temporário, banda das verificações integrais, concorrência dos workers de cifra, replicação e integridade, tempos de recuperação e operações abandonadas. Dimensionar volume de leitura periódica, custos de requisições e transferência S3 e impacto de storage frio. | Homologação de infraestrutura | Pendente | RT-047 |
| RT-052 | Estratégia de integridade em larga escala | [RF024](../rf/RF024.md) | **Prioridade alta.** Definir uma estratégia segura e economicamente viável para verificar milhões de objetos por cápsula. [Diretrizes](#rt-052--estratégia-de-integridade-em-larga-escala) | Antes da homologação de produção | Pendente | [PD-01 e PD-13](PENDING_DECISIONS.md), RT-048 e RT-051 |

### RT-052 — Estratégia de integridade em larga escala

O cenário de referência considera 5 milhões de vídeos por cápsula, 40 MB por vídeo e duas cópias, totalizando aproximadamente 400 TB armazenados. A estratégia deve considerar segurança, volume de dados e custos ao longo do período de preservação.

- Priorizar mecanismos nativos do fornecedor de Object Storage para a verificação integral periódica em produção. Reservar a VPS para usos específicos e manter o mecanismo RF024 como alternativa independente para testes, auditorias e recuperações.
- Estudar Amazon S3 Batch Operations Compute Checksum, S3 Inventory, Versioning, Object Lock e replicação entre regiões e contas como opções de avaliação da PD-01.
- Validar se o checksum calculado pelo fornecedor corresponde ao SHA-256 do envelope completo registrado no PostgreSQL. Definir proteção independente para os hashes confiáveis.
- Estudar a verificação de objetos em Glacier e Glacier Deep Archive. Avaliar a recuperação corretiva direta entre storages para evitar transferências desnecessárias pela VPS.
- Comparar verificações integrais em frequências candidatas, verificações por amostragem e estratégias híbridas. Impedir a habilitação automática, em produção, da configuração de verificações integrais periódicas de DEV.
- Avaliar custos de armazenamento, leitura, requisições, processamento e transferência. Projetar os custos acumulados em 10, 20 e 30 anos.
