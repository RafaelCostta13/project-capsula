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
| RT-016 | Divergência documental da PD-21 | [RF004](../rf/RF004.md) | O RF004 cita uma entrada ausente no índice oficial. | Antes da recuperação criptográfica | Pendente | — |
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
| RT-041 | Auditoria abrangente da aplicação | RF020 | Cobrir autenticação e recuperação, autorização e fronteira administrativa, grants PostgreSQL, regras de negócio, cápsulas, depósitos e vídeo, custódia e identidade efetiva, nonces e orçamento, criptografia e descriptografia, integridade, replicação, pagamentos, abertura, backup, restauração, concorrência, disponibilidade e privacidade. | Homologação integrada e antes de produção | Pendente | [Plano](HOMOLOGATION_PLAN.md) |
| RT-042 | Confirmação inicial independente de Capsule Keys | RF020 | Definir como comprovar a derivação pela MASTER offline correspondente em cápsulas novas e como auditar essa confirmação sem expor segredos. | Antes de qualquer criptografia real | Bloqueante | [Custódia](../crypto/CAPSULE_KEY_CUSTODY.md) |

## Nonces e orçamento

| ID | Tema | Origem | Revisão necessária | Marco | Estado | Referência |
| --- | --- | --- | --- | --- | --- | --- |
| RT-043 | Orçamento criptográfico definitivo | RF021 | Avaliar volume, tentativas inválidas, duração, risco agregado e política de esgotamento. | Antes de criptografia real | Bloqueante | PD-09 |
| RT-044 | Durabilidade e fencing da autoridade | RF021 | Validar armazenamento físico, perda do host, split-brain, revogação de escritores e descarte de reservas já entregues. | Antes de criptografia real | Bloqueante | ADR-014 |
| RT-045 | Recuperação de desastre da autoridade | RF021 | Homologar backup e restauração com prova externa de continuidade, incluindo reservas sem envelope. | Antes de criptografia real | Bloqueante | PD-21, RT-016 |
| RT-046 | Orçamento de compromissos comerciais | RF021 | Projetar capacidade para depósitos assumidos, mensagens e novas tentativas. | Pagamentos e selagem | Pendente | RF021 |
| RT-047 | Carga da autoridade | RF021 | Medir contenção e capacidade com concorrência prolongada, falhas de rede e cenários de infraestrutura de produção. | Homologação de infraestrutura | Pendente | Plano de homologação |

## Envelopes e selagem

| ID | Tema | Origem | Revisão necessária | Marco | Estado | Referência |
| --- | --- | --- | --- | --- | --- | --- |
| RT-048 | Publicação definitiva e reconciliação | RF022 | Publicar a mesma tentativa nas cópias, verificar digest e tamanho, reconciliar transferências incertas, limpar artefatos órfãos e impedir sobrescrita de outra tentativa. | RF023 | Pendente | [Contrato interno](../crypto/CAPSULE_API_INTEGRATION.md) |
| RT-049 | Vínculo entre revisão, criptografia e selagem | RF022 | Vincular revisão aprovada, tentativa e publicação de forma transacional. Conferir condições comerciais e expiração e integrar a mensagem privada. | RF023 e selagem | Bloqueante antes de selagem real | RN-008 e RN-010 |
| RT-050 | Descriptografia operacional autenticada | RF022 | Projetar liberação após autenticação integral e autorização por titular, estado e data, com consumo de recursos limitado. | Abertura e recuperação | Bloqueante antes de liberar memórias reais | [Validação](../crypto/CRYPTO_VALIDATION.md) |
| RT-051 | Capacidade do processamento criptográfico | RF022 | Medir CPU, memória, disco temporário, concorrência e throughput com carga e falhas representativas. | Homologação de infraestrutura | Pendente | RT-047 |
