# Segurança do MFA de clientes

## Credenciais e sessões

A ativação exige sessão normal elegível ou sessão restrita em `contacts_verified`, senha atual, PIN de e-mail de finalidade própria e confirmação do TOTP. O segredo aleatório tem 160 bits. A API entrega Base32 e URI otpauth só ao iniciar a configuração. O cliente deve tratar essa resposta como credencial. Depois da confirmação, a API retorna apenas estado e saldo de códigos na consulta.

A chave dedicada de 256 bits é externa à aplicação e às tabelas. A carga usa `ActiveSupport::MessageEncryptor` com AES-256-GCM e finalidade derivada de domínio de cliente, titular, UUID e tipo de registro. Uma carga pendente não abre como ativa, e a cópia para outro titular ou registro é rejeitada. Perda ou configuração inválida da chave fecha o login e a retomada de uma identidade com MFA. Restaurar o banco requer a chave correspondente, protegida separadamente e fora do banco. Recuperação excepcional, rotação e reconciliação de intervalos e consumos após restauração dependem de procedimento aprovado.

O TOTP aceita o intervalo atual, o anterior e o próximo. Cada credencial conserva o último intervalo aceito, inclusive o usado para ativação. O valor é monotônico. Aceitar antecipadamente um intervalo impede que intervalos anteriores sejam aceitos em seguida. Os códigos de recuperação MFA contêm 128 bits, têm prefixo `mfa-`, são apresentados uma vez e persistem apenas por SHA-256. O código pessoal do RF008 usa formato, tabela e finalidade distintos. [RFC 6238](https://www.rfc-editor.org/rfc/rfc6238)

## Mudanças de segurança

A renovação de códigos exige senha e TOTP. A substituição exige senha e TOTP ou um código de recuperação MFA, consumido na autorização. A nova credencial só passa a valer após confirmação. A desativação exige senha, TOTP e prova de e-mail da finalidade de desativação. Ativação, substituição e desativação revogam sessões normais, sessões restritas e contextos anteriores. A recuperação de senha mantém o MFA e revoga os contextos e autorizações temporários.

O contexto intermediário usa cookies independentes, segredos opacos de 256 bits, CSRF, Origin exato e limite de cinco tentativas em até cinco minutos. A impressão do digest da senha e o identificador da credencial impedem concluir um contexto com credencial substituída. Para o RF008, a prova recente de TOTP é opaca, consumível, limitada à sessão de origem e restrita à finalidade `password_recovery_code`. Nenhuma dessas provas é aceita no lugar da sessão cliente.

Os eventos de segurança são gravados junto da alteração e processados pelo Solid Queue. A entrega simulada usa e-mails verificados, sem enviar segredos ou códigos. TOTP e códigos de recuperação continuam suscetíveis à captura por phishing. Sincronização do relógio, proteção da chave, homologação de canais e recuperação excepcional permanecem dependências operacionais. [Backlog técnico](../project/TECHNICAL_REVIEW_BACKLOG.md)
