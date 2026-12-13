# ADR-007 — Verificação de contatos em DEV

**Estado** Implementado em development e test com habilitação explícita.

Desafios usam HMAC-SHA256 com chave exclusiva. O código existe em memória na API e no adaptador e viaja temporariamente cifrado no PostgreSQL com `ActiveSupport::MessageEncryptor`. A fila recebe apenas a identidade do desafio. A escolha permite processamento assíncrono sem gravar texto puro ou adicionar outro serviço de transporte. Os dois processos usam o banco compartilhado para uma fronteira de commit que inclui a revogação do desafio anterior e o enqueue. Uma futura separação física de Solid Queue exigirá reavaliar essa garantia. [Integridade transacional do Solid Queue](https://guides.rubyonrails.org/active_job_basics.html#transactional-integrity-on-jobs)

As FKs compostas vinculam contato e identidade. O UUID identifica a versão do e-mail e o telefone tem versão explícita para a troca no mesmo registro. Locks no usuário coordenam emissão, consumo, entrega e correção. O estado `contacts_verified` registra conclusão técnica. As APIs em versão anterior devem ser substituídas antes de habilitar a nova funcionalidade, pois o RF005 anterior ao RF007 desconhece esse estado.

A comunicação permanece simulada. Aprovação de provedores, regras de recuperação, retenção de cadastros abandonados, aceites e ativação comercial exigem as decisões próprias. [Segurança](../security/CONTACT_VERIFICATION.md)
