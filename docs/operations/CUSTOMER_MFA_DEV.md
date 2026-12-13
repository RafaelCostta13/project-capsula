# MFA de clientes em DEV

1. Aplique a migration uma vez e substitua todas as APIs e workers antes de habilitar o MFA. Versões antigas do login desconhecem a exigência do segundo fator.
2. Configure `CUSTOMER_MFA_ENABLED=true` em development ou test e gere `CUSTOMER_MFA_ENCRYPTION_KEY` com `openssl rand -hex 32`. Mantenha a chave dedicada e externa ao banco, ao código e aos logs. Réplicas compartilham a mesma chave no ambiente.
3. Configure Origin, CSRF e o transporte simulado de e-mail conforme o RF005 e o RF007. Mantenha relógios dos processos sincronizados. [Verificação DEV](CONTACT_VERIFICATION_DEV.md)

| Variável | Padrão DEV |
| --- | --- |
| `CUSTOMER_MFA_ENABLED` | `false` |
| `CUSTOMER_MFA_ENCRYPTION_KEY` | Chave externa obrigatória quando há operações MFA |
| `CUSTOMER_MFA_MAX_ATTEMPTS` | 5, configurável entre 1 e 5 |
| `CUSTOMER_MFA_TTL_SECONDS` | 300 segundos, máximo de 300 |
| `CUSTOMER_MFA_RETENTION_SECONDS` | 604800 segundos para registros técnicos |

As cotas de hora fixa da conclusão são 60 por IP, 25 por titular e cinco por contexto. A gestão admite 60 por IP e 30 por titular, com dez por identificador quando aplicável. A solicitação de e-mail admite 40 por IP, 15 por titular e dez por contato, além dos limites de entrega do RF007.

## Jornada

- Consulte `GET /api/v1/auth/mfa` com uma sessão elegível. Solicite o PIN em `POST /api/v1/auth/mfa/email_challenges` com finalidade `mfa_setup`. Envie senha e PIN para `/setup`.
- Cadastre Base32 ou URI otpauth em um autenticador e confirme o TOTP em `/setup/confirm`. Guarde os dez códigos de recuperação em local seguro. Autentique-se novamente.
- Login ou retomada com MFA retorna 202 e cookies intermediários. Envie TOTP ou um código de recuperação em `/complete`, com Origin e o CSRF intermediário. A sessão resultante é normal ou restrita conforme a operação original.
- Use `/replacement` para autorizar outro autenticador e `/setup/confirm` para concluir. Use `/recovery_codes` com senha e TOTP para renovar os códigos. Na desativação, peça PIN com finalidade `mfa_disable` e envie em `/disable` junto da senha e do TOTP. A emissão do código pessoal do RF008 usa uma prova nova de `/proofs` quando MFA está ativo. [OpenAPI](../api/openapi.yaml)

Os envios são simulados. A captura de PINs para ensaio ocorre em memória no ambiente isolado de teste. A manutenção elimina cargas pendentes expiradas e registros técnicos após retenção. A reversão da migration é bloqueada enquanto houver credencial MFA ativa. Drene os avisos pendentes antes de voltar a uma versão que não conheça seus jobs. A restauração exige chave compatível e verificação do estado de consumos antes de voltar a aceitar autenticações. [Segurança](../security/CUSTOMER_MFA.md)
