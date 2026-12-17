# Projeto Cápsula — Arquitetura

**Versão:** 1.0 | **Data:** 06/12/2026

## 1. Modelo aprovado
API-First, REST/JSON versionada (/api/v1), OpenAPI, Ruby on Rails API Only, monólito modular, PostgreSQL, Solid Queue para jobs e agendamento. Frontends independentes desde o início, sem renderização de HTML pelo Rails. Não utilizar microserviços, Redis ou Kubernetes inicialmente.

Domínios: autenticação, usuários, cápsulas, depósitos, mídia, criptografia, storage, pagamentos, notificações, agendamento, administração, monitoramento e auditoria. Adaptadores para integrações externas. API é fonte de verdade de validações e autorizações. Aplicativos móveis futuros consumirão a mesma API.

## 2. Projetos e stack
| Projeto | Stack |
|---|---|
| capsule-api | Ruby/Rails, PostgreSQL, Solid Queue, OpenSSL, FFmpeg/FFprobe, aws-sdk-s3, Docker Compose |
| capsule-web | Vue.js 3, TypeScript, Vite, Vue Router, Pinia quando necessário, Tailwind CSS, Flowbite, Flowbite Icons |
| capsule-admin | Mesma stack frontend; aplicação e acesso independentes |
| capsule-key-manager | Python, PySide6, Cryptography (stack de referência; empacotamento a definir) |
| capsule-video-lab | Vue.js, TypeScript, Vite; WebCodecs e FFmpeg.wasm em avaliação; FFmpeg nativo como referência/contingência |

Versões exatas e compatibilidade de componentes a definir na implementação. Design System próprio por produto; DESIGN_SYSTEM_CORE.md como base compartilhada e DESIGN_SYSTEM.md específico, conforme metodologia de design.

## 3. Fronteiras de confiança
- Público: Capsule Web e processo público da API.
- Privado: Capsule Admin e entrada administrativa da API, VPN (WireGuard como referência), firewall, contas administrativas separadas e 2FA. VPS administrativa separada da VPS pública em produção, conforme arquitetura aprovada; distribuição final dos processos a definir.
- Offline: Capsule Key Manager e MASTER; sem comunicação de rede direta com a plataforma.

Mesmo código-fonte Rails poderá executar processos públicos e privados com rotas e credenciais distintas. Rotas administrativas não habilitadas no processo público. Painel não acessa banco diretamente; API aplica autorização. Credenciais de banco, storage e workers limitadas por função. Separar servidores reduz exposição, mas não impede acesso privilegiado a segredos do servidor comprometido.

## 4. Desenvolvimento e armazenamento
Serviços Docker de referência: app, api-internal, db, worker, storage-primary, storage-secondary, frontend web e admin. Redes pública, privada e de infraestrutura segmentadas; exposição apenas das portas necessárias. Duas instâncias SeaweedFS independentes, com endpoints, credenciais e volumes próprios; API S3. PostgreSQL guarda metadados, não vídeos. Dois containers no mesmo host simulam falhas lógicas, não redundância física.

Abstração de storage deve permitir substituir provedores e simular falhas, recuperação e latência de armazenamento frio. Quantidade definitiva de cópias e fornecedores de produção não aprovados. Separação em buckets temporários/selados/liberados é proposta, não obrigação de mover objetos fisicamente. Object Lock e recursos S3 precisam de testes na versão selecionada e nos fornecedores.

## 5. Mídia
Processamento prioritário no navegador; servidor como fallback; dispensar recompressão quando arquivo satisfizer requisitos, sujeito a validação. Backend valida independentemente do cliente. Compressão assíncrona via worker; limitar recursos e concorrência. Criptografia exclusivamente no backend, após aprovação do vídeo, antes do armazenamento redundante; prévias e originais temporários privados. Video Lab valida qualidade, tempo, compatibilidade, tamanho, consumo de memória quando mensurável e falhas em Android/iOS e desktop. Limites de upload, codecs, bitrate e resolução finais pendentes; meta 30–40 MB, duração máxima 60 s. Referência experimental: MP4/H.264/AAC, 1080p, 30 FPS, até 40 MB, original até 500 MB, sem aumentar resolução artificialmente.

## 6. Agendamento e operações
Jobs persistentes, idempotentes, com estados independentes para depósito, pagamento, abertura e notificações. A abertura não depende do êxito de notificações. Preparar recuperação do storage frio antecipadamente, sempre mantendo conteúdo inacessível ao usuário até a data; calendário técnico a definir. Automatizar processamento, integridade, alertas, limpeza temporária e recuperação de cópias; exigir intervenção para criação/publicação, geração operacional de chaves, prorrogação e exclusão definitiva.

Capsule Admin monitora API, PostgreSQL, workers, agendador, storages, notificações, pagamentos, backups e incidentes. Monitoramento independente da VPS pública; considerar monitor externo para indisponibilidade simultânea. Alertas críticos imediatos e relatórios periódicos são desenho de referência, frequências a detalhar.

## 7. Ambientes
| | DEV | STAGING | PROD |
|---|---|---|---|
| Finalidade | Desenvolvimento | Homologação | Clientes reais |
| Dados | Fictícios | Fictícios | Reais |
| Pagamentos | Simulados | Sandbox | Reais |
| Notificações | Simuladas | Contatos de teste | Reais |
| Chaves | Independentes | Independentes | Independentes |

Bancos, credenciais, storages e MASTER separados; não copiar vídeos reais para testes. Docker nos serviços web/backend; utilitário offline não requer Docker. Infraestrutura de STAGING pendente.

## 8. Backup aprovado
Backup PostgreSQL automático e diário, PITR (backup base + arquivamento WAL contínuo), cópia fora da VPS principal, criptografia obrigatória e teste de restauração. Ferramentas, retenção, frequência de testes, RPO/RTO e fornecedor pendentes. Proteger parâmetros de derivação, metadados e configurações; impedir reintrodução indevida de dados excluídos. MASTER nunca entra no backup online.

## 9. Engenharia e entrega
Git, repositórios GitHub privados, GitHub Actions, SemVer, builds Docker automáticos para serviços aplicáveis, DEV manual, STAGING automático após validações, PROD apenas após autorização do responsável. Rollback documentado e condicionado à compatibilidade de migrações. Branches sob controle do responsável.

Toda alteração de código exige testes unitários e automatizados pertinentes. Testes de integração, API, segurança, criptografia, recuperação, desempenho, regressão e E2E existem e são executados conforme impacto. Homologação abrangente antes de produção; testes pesados conforme necessidade, não indiscriminadamente a cada RF. Registrar executados, resultados e não executados. RSpec, Vitest/Playwright e Pytest são ferramentas de referência a confirmar por repositório.

## 10. Documentação por repositório
AGENTS.md, README.md, skills pertinentes, documentação de banco/endpoints, ADRs, testes e RFs com critérios de aceitação. Documentos especializados de criptografia, chaves, storage, backup e recuperação serão elaborados junto à implementação. Não criar segredos reais em exemplos.

## Ciclo de vida e disponibilidade comercial

O PostgreSQL é a autoridade de estado, versão e histórico de primeira publicação. Em DEV, thumbnails de apresentação ficam em volumes dedicados. A API administrativa escreve e o servidor estático lê apenas o volume público. A distribuição entre VPS independentes depende da futura infraestrutura de produção. A coordenação futura com pagamentos usa a mesma linha da cápsula para arbitrar edição de data, retorno a rascunho e confirmação dos compromissos. A prontidão comercial considera homologação, configuração e disponibilidade por operação de forma independente do estado administrativo. [ADR](../adr/ADR-011-publicacao-e-capas.md)

## Autoridade de nonces em DEV e TEST

Uma instância PostgreSQL com rede, volume, papéis e migrations próprios
conserva os contadores fora do domínio de restauração do banco primário. O
monólito usa conexão direta e separa consulta de reserva. A restauração é
coordenada fora da aplicação. Ausência de continuidade mantém as escritas
bloqueadas. [ADR-014](../adr/ADR-014-autoridade-de-nonces.md)

## Preservação redundante em DEV e TEST

O perfil `worker-crypto` registra o envelope v1 e verifica a cópia primária. O perfil `worker-storage` replica e verifica os mesmos bytes no SeaweedFS secundário e confirma a revisão aprovada em transação. O catálogo PostgreSQL guarda a associação histórica, as cópias e os candidatos de cada PUT. Solid Queue transporta o UUID do envelope. Os dois storages têm credenciais e volumes distintos no ambiente sintético. [ADR-015](../adr/ADR-015-preservacao-redundante-de-envelopes.md)

## Integridade e recuperação em DEV e TEST

O RF024 monitora envelopes confirmados pelo RF023. O processo `worker-integrity` usa filas próprias, lê ciphertext nos dois storages e registra observações e incidentes no PostgreSQL. O agendador limita o lote, verifica HEAD e realiza leituras integrais por SHA-256. Uma cópia corretiva é criada em nova localização, relida integralmente e selecionada sob lock e lease persistente. A API administrativa lê apenas incidentes e a última coleta operacional. [ADR-016](../adr/ADR-016-integridade-e-recuperacao-corretiva.md)
