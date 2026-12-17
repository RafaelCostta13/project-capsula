# Projeto Cápsula — Segurança, criptografia e privacidade

**Versão:** 1.0 | **Data:** 06/12/2026

## 1. Requisitos fundamentais
Acesso somente ao próprio conteúdo; nenhuma abertura antecipada ordinária; administração sem visualização rotineira; conteúdo selado protegido contra exclusão/sobrescrita; autorização explícita para exclusão definitiva; auditoria de operações sensíveis. Segurança em camadas: TLS, autenticação, autorização no servidor, isolamento de rede e credenciais, criptografia, redundância e recuperação.

## 2. Criptografia aprovada conceitualmente
- MASTER aleatória de 256 bits gerada por CSPRNG, exclusivamente física/offline, sem cópia permanente na plataforma.
- Uma chave operacional de 256 bits por cápsula, derivada deterministicamente via HKDF-SHA256 (RFC 5869), com UUID permanente, salt e contexto/versionamento preservados.
- AES-256-GCM para vídeos e mensagens. SHA-256 para integridade dos objetos criptografados. Não inventar algoritmos; usar bibliotecas consolidadas (OpenSSL/Ruby e Cryptography/Python).
- Criptografar uma vez e armazenar cópias do mesmo objeto criptografado. Preservar nonce, tag, versão e metadados necessários para restauração.
- Nonce exclusivo por operação sob a mesma chave, inclusive mensagens, retries e restaurações. Definir estratégia de unicidade, limites de uso por chave e formato autenticado antes da implementação; capacidade comercial ilimitada não elimina limites criptográficos.
- Capsule Keys são protegidas em repouso e transitam temporariamente pelo cliente administrativo autorizado no fluxo manual. A API pública, o navegador público e workers de mídia ficam fora do fluxo. A MASTER permanece offline, fora do servidor, de .env, backups online e repositórios.
- Em DEV/TEST, o RF020 usa AES-256-KWP, KEK independente e segredo de identidade independente da KEK. Os arquivos são montados somente no processo de custódia. A confirmação inicial independente é pré-condição de uso operacional. Produção, rotação e recuperação abrangente seguem em homologação. [Custódia](../crypto/CAPSULE_KEY_CUSTODY.md)

A derivação conceitual é HKDF(MASTER, salt, contexto + UUID, 32 bytes). A codificação exata dos parâmetros, separação de domínio, versão e vetores de teste deverão ser especificados e preservados; não tratar esta expressão como contrato binário implementável.

## 3. Capsule Key Manager
Aplicativo independente, executado em máquina confiável desconectada da rede. Sem telemetria, banco de dados, chamadas externas ou armazenamento permanente da MASTER. Gerar MASTER, derivar/recuperar chave operacional, validar, preparar backup físico e exportação segura. Minimizar exposição em memória, arquivos temporários, clipboard e impressão. Python não permite garantir eliminação de todas as cópias de memória; documentar limitações.

Fluxo: plataforma gera UUID/salt/versão; exporta parâmetros não secretos; utilitário offline recebe parâmetros e MASTER; deriva chave; valida reprodução; transfere apenas chave operacional por procedimento seguro; plataforma valida configuração antes de publicação. Quantidade de cópias físicas da MASTER pendente (duas em locais distintos recomendadas, não aprovadas explicitamente).

Testes obrigatórios: vetores conhecidos RFC 5869, equivalência Python/Ruby, recuperação determinística, rejeição de chave/tag incorreta e adulteração, teste de recuperação antes da comercialização. Referências técnicas: RFC 5869, NIST SP 800-38D, FIPS 180-4, RFC 9562. Verificar revisões aplicáveis na implementação.

## 4. Limitações do modelo
Perda da chave operacional é recuperável com MASTER e parâmetros íntegros. Perda definitiva de ambas torna o conteúdo irrecuperável. Vazamento de uma chave operacional compromete potencialmente todos os depósitos daquela cápsula; vazamento da MASTER pode comprometer todas as cápsulas derivadas. Não há isolamento criptográfico individual entre vídeos da mesma cápsula. Bloqueio temporal é controle de aplicação/infraestrutura, não garantia criptográfica absoluta contra quem detém chave e arquivo. Não anunciar inviolabilidade absoluta ou criptografia ponta a ponta. Rotação/revogação após comprometimento e preservação dos parâmetros devem ser detalhadas.

## 5. Autenticação e autorização
Contas de clientes e administração separadas; 2FA administrativo obrigatório e opcional para clientes; verificação de contatos, senhas com hash apropriado, código de recuperação de uso único protegido por hash, rate limiting, proteção e revogação de sessões. Alterações sensíveis exigem validação adicional e notificação. API verifica propriedade, estado e data antes de liberar conteúdo. Links seguros com validade própria e autenticação/autorização; não expor objetos selados diretamente. Verificar autenticidade AES-GCM antes de entregar texto claro. Não persistir vídeos descriptografados desnecessariamente.

## 6. Infraestrutura e processamento
Administração privada por VPN/firewall, sem rotas administrativas no processo público. Menor privilégio para banco, jobs, storage e chaves. Storage privado; proteção de imutabilidade a validar. FFmpeg/FFprobe isolados com limites de CPU, memória, tempo e acesso; validação de arquivos não confiáveis no servidor. HTTPS em produção; detalhes TLS e política de segredos a definir. Separação DEV/STAGING/PROD. Monitoramento e logs sem conteúdo privado ou segredos.

## 7. Exclusão, integridade e recuperação
Verificar cópias criptografadas via SHA-256 sem acessar memórias em claro; reparar usando cópia íntegra e alertar incidentes. Frequências e custos dependem do fornecedor. Exclusão definitiva somente após autorização explícita e validação de elegibilidade; reautenticação/2FA e auditoria como desenho de referência. Confirmar remoção de todas as cópias/versões aplicáveis; não declarar concluída enquanto houver falha. Evitar corrida entre prorrogação, autorização e execução. Política de imutabilidade deve ser compatível com obrigações legais de exclusão.

## 8. Privacidade e resposta a incidentes
Minimização de dados; sem CPF no cadastro, dados de cartão, análise semântica rotineira, venda de dados, treinamento de IA com memórias ou exposição pública. Direitos legais e exceções requerem procedimento auditado; não presumir que selamento elimina direitos. Revisão jurídica pré-lançamento e plano de incidentes obrigatórios. Definir retenção de logs, backups, dados financeiros e tratamento de solicitações. Monitoramento independente, testes de restauração e documentação de recuperação. Nenhum teste utiliza memórias reais em DEV/STAGING.

## Continuidade de nonces em DEV e TEST

Nonce e orçamento são reservados juntos pela identidade efetiva da chave. A
autoridade PostgreSQL fica fora do domínio de restauração primário. Após
reinício da autoridade, a retomada sintética exige reconciliação e uma nova
época. A evidência externa e a exclusão de escritores obsoletos são partes
do procedimento de recuperação. Durabilidade física, fencing da cifra e
orçamento definitivo permanecem sujeitos a homologação.
[Procedimento](../operations/NONCE_AUTHORITY_DEV.md)

## Execução criptográfica sintética

O perfil interno de execução única `worker-crypto` exige DEV ou TEST,
login PostgreSQL próprio e associação histórica reservada ao ensaio.
O serviço usa uma credencial S3 de leitura dos prefixos temporários e
os segredos de custódia montados somente para leitura. O commit da
reserva RF021 imediatamente anterior ao AES-GCM confirma época,
continuidade e autorização naquele instante. A suspensão exige
encerrar processos antigos e descartar reservas em memória. A exclusão
durável de escritores obsoletos continua em RT-044. Logs registram
códigos fixos e a finalidade, e o verificador descarta o plaintext.
[Operação DEV](../operations/CRYPTO_WORKER_DEV.md)

## Fronteira de preservação sintética

O perfil de replicação lê ciphertext no primário e grava e lê ciphertext no secundário. A autorização de objeto se limita ao bucket privado de preservação. O perfil usa `capsule_storage`, sem montagens de custódia ou acesso à rede da autoridade de nonces. A confirmação exige tamanho e digest obtidos por leituras reais nos dois destinos e revalidação da aprovação sob lock. As localizações selecionadas e a identidade do envelope são imutáveis no catálogo. Os testes cobrem material sintético e a homologação de proteção física permanece em RT-048. [Privilégios](../database/POSTGRESQL_ACCESS.md) · [Procedimento](../operations/ENCRYPTED_STORAGE_DEV.md)

## Fronteira de integridade e recuperação sintética

A referência confiável é o digest imutável do catálogo RF023. O papel `capsule_integrity` acessa metadados indispensáveis, suas duas filas e a saúde operacional. As identidades de storage leem envelopes e gravam exclusivamente candidatos corretivos no subdiretório `repair`. Custódia, plaintext, autoridade de nonces e exclusão ficam fora dessa fronteira. O SHA-256 depende da confiabilidade do catálogo. A homologação física e coordenação de exclusão definitiva permanecem pendentes. [Operação e permissões](../operations/ENCRYPTED_INTEGRITY_DEV.md)
