# ADR-009 — MFA de clientes por TOTP

**Estado** Implementado em DEV e test com habilitação explícita.

Mantemos a autenticação própria para preservar o modelo de identidades, sessões e recuperação. OAuth e OIDC foram considerados como alternativas de delegação. Introduziriam outra fronteira operacional e dependência de um emissor de identidade para fluxos que a política do projeto mantém sob a API. O MFA de cliente é opcional. A política administrativa exige MFA e sua aplicação pertence ao RF010, com identidades e rotas privadas separadas.

O TOTP usa ROTP e o perfil SHA-1, seis dígitos, 30 segundos e tolerância de um intervalo em cada direção. O PostgreSQL mantém o último intervalo aceito. O lock do usuário abrange o consumo de TOTP ou código de recuperação e a emissão da sessão. O contexto intermediário dura até cinco minutos, revalida a credencial e a impressão do digest da senha, e só serve para emitir a sessão originalmente solicitada. [RFC 6238](https://www.rfc-editor.org/rfc/rfc6238) · [ROTP](https://github.com/mdp/rotp)

Segredos ativos e pendentes usam AES-256-GCM via Active Support, com chave externa e finalidade vinculada ao UUID do cliente e do registro. A confirmação do dispositivo gera dez códigos de 128 bits e persiste os digests. O mesmo lock coordena geração, substituição, desativação e recuperação de senha. Sessões e contextos anteriores são revogados nas mudanças da política. Na recuperação de senha, o segredo e os códigos de MFA são preservados. A emissão do código pessoal do RF008 exige uma prova TOTP consumível quando há credencial ativa.

Tabelas e FKs do cliente são explícitas. O RF010 pode reutilizar os padrões de TOTP, cifragem e coordenação, com outro domínio, outro contexto criptográfico e associações administrativas próprias. Provisão administrativa, rotação de chave, sincronização de relógio e recuperação excepcional continuam no backlog. [Segurança](../security/CUSTOMER_MFA.md) · [Backlog](../project/TECHNICAL_REVIEW_BACKLOG.md)
