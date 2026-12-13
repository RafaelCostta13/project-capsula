# Fundação de autenticação

O RF005 oferece login por e-mail verificado e senha a clientes com declaração de maioridade, dois a cinco e-mails verificados e WhatsApp verificado. `me` reavalia essa elegibilidade. A declaração registrada e o perfil de contatos integram o ensaio DEV. Verificação documental, aceites e políticas definitivas de conta permanecem pendentes em PD-16.

## Credenciais e sessões

Senhas são processadas pelo `has_secure_password` e BCrypt 3.1.22 com salt individual. A atribuição exige pelo menos 15 caracteres e no máximo 72 bytes, inclusive para Unicode UTF-8. Espaços são preservados. Atribuições inválidas são rejeitadas antes do hash. SHA-256 tem outra função nesta camada e identifica tokens de alta entropia. AES-GCM e SHA-256 de objetos pertencem aos contratos de conteúdo. O custo BCrypt é 12 em DEV e nos ambientes futuros deste código. Somente Rails test usa o custo mínimo da biblioteca. [Rails SecurePassword](https://api.rubyonrails.org/classes/ActiveModel/SecurePassword/ClassMethods.html) · [BCrypt Ruby](https://rubygems.org/gems/bcrypt/versions/3.1.22)

Cada login cria dois valores opacos de 256 bits independentes. PostgreSQL guarda seus digests SHA-256 separados. O cookie de sessão fica HttpOnly. O frontend lê apenas o cookie de CSRF. Ambos são host-only com caminho raiz, SameSite=Lax, expiração correspondente à sessão e Secure em HTTPS. O prefixo `__Host-` é usado nos nomes HTTPS. HTTP só admite a variante DEV quando explicitamente configurada e o host é loopback.

A validade absoluta inicial é de 24 horas. A inatividade expira em 60 minutos por padrão, com atualização de `last_seen_at` em intervalos de 60 segundos, por update condicional e monotônico. O GET autenticado atualiza apenas essa atividade técnica para medir uso da sessão. A granularidade pode fazer a sessão expirar até um intervalo antes da última atividade observada. A expiração é verificada a cada uso e a validade absoluta fica fixa. Uma requisição já autorizada pode concluir durante revogação concorrente. Operações sensíveis futuras precisarão de controle transacional adicional.

O login sempre emite novos tokens, revoga a sessão válida anterior apresentada e preserva as demais. Logout revoga apenas a sessão corrente antes de limpar os cookies. Existe revogação interna, idempotente, de todas as sessões de um usuário. Os registros e limites ficam no PostgreSQL compartilhado pelas réplicas. A identidade corrente fica no controller da requisição, com jobs independentes do contexto de navegador.

## Origem, CSRF e limites

Login exige Origin autorizado, JSON e o cabeçalho não simples `X-Capsule-Client: web`. O middleware verifica o preflight, limita a leitura do corpo a 4096 bytes e retira os parâmetros de login do fluxo padrão de parsing e logs do Rails. Logout exige Origin autorizado e, quando a sessão é válida, o `X-CSRF-Token` cujo digest corresponde ao da sessão. O cookie CSRF permanece no hostname comum ao recarregar a página, então o cliente pode relê-lo sem rotacionar tokens. O CORS usa comparação exata de origens configuradas, métodos e cabeçalhos por rota e credenciais apenas para a origem autorizada. Respostas de autenticação usam `Cache-Control: no-store`. [Orientações de CSRF da OWASP](https://cheatsheetseries.owasp.org/cheatsheets/Cross-Site_Request_Forgery_Prevention_Cheat_Sheet.html)

O limitador reserva tentativas antes de BCrypt, em janelas fixas de 900 segundos por padrão. A cota inicial é 30 por IP e 5 por identidade canônica. A transação do PostgreSQL adquire os contadores na ordem IP, identidade. Tentativas admitidas consomem cota inclusive em sucesso. Uma identidade bloqueada pode consumir a cota disponível de IP. IP bloqueado não cria contadores de identidade. O 429 informa o tempo restante da janela no cabeçalho `Retry-After`. Janelas fixas admitem rajadas na fronteira e terceiros podem consumir a cota de uma identidade. No DEV o endereço vem diretamente de `REMOTE_ADDR`, sem confiar em cabeçalhos proxy de clientes. A futura topologia de proxies e borda depende de PD-12.

Os identificadores são HMAC-SHA256 de finalidade, janela configurada e valor. A troca da chave HMAC reinicia as cotas efetivas e as linhas antigas envelhecem por retenção. Limpeza técnica por Solid Queue reduz o estoque acumulado. Bancos indisponíveis e configuração ausente fecham o login. Erros de credenciais, contas inexistentes e inelegíveis compartilham HTTP 401 e mensagem genérica. BCrypt fictício com mesmo custo reduz diferenças de tempo, que ainda podem existir devido às consultas e ao provisionamento do processo.

Os logs técnicos conservam contexto Rails de requisição e status. Campos de cookies, e-mails, telefone e credenciais passam por filtros. A política de logs da futura borda deve evitar cabeçalhos de autenticação e corpos de requisição. Esses registros têm finalidade técnica; auditoria comercial pertence a seus próprios requisitos.

## Fronteira administrativa

A autenticação administrativa tem perfis, rotas, sessões, MFA e credenciais de banco próprios. [Segurança administrativa](ADMINISTRATION.md)

## Cadastro pendente

O RF006 mantém a sessão restrita em tabela e cookies próprios. O login normal recusa os estados `pending_verification` e `contacts_verified`. Os testes do RF005 continuam usando identidades sintéticas com os requisitos preexistentes de autenticação satisfeitos. [Segurança do cadastro](REGISTRATION_SECURITY.md)

## Recuperação de senha

A validação da senha e a emissão da sessão normal passam a compartilhar o lock do usuário com a redefinição de senha. A retomada do cadastro já usa o mesmo lock. [Segurança da recuperação](PASSWORD_RECOVERY.md)

## MFA de clientes

Com MFA ativo, login e retomada aceitam a senha como primeiro fator e retornam um contexto temporário dedicado. TOTP ou código de recuperação MFA conclui a sessão originalmente solicitada. [Segurança MFA](CUSTOMER_MFA.md)
