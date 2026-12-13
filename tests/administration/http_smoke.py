"""Run against a disposable RF010 Compose project. All secrets remain in memory."""
import errno
import http.client
import http.cookies
import json
import os
import pty
import re
import secrets
import select
import subprocess
import sys
import time

compose = sys.argv[1:]
admin_address = os.environ["RF010_ADMIN_SERVER"].replace("127.0.0.1", "localhost")
public_address = os.environ["RF010_PUBLIC_SERVER"].replace("127.0.0.1", "localhost")
tag = secrets.token_hex(10)
email = f"operador-{tag}@example.invalid"
client_email = f"cliente-{tag}@example.invalid"
initial = "synthetic-initial-" + secrets.token_hex(16)
chosen = "synthetic-chosen-" + secrets.token_hex(16)
protected = [email, client_email, initial, chosen, os.environ["ADMIN_TOTP_ENCRYPTION_KEY"],
             os.environ["ADMIN_AUTH_RATE_LIMIT_HMAC_SECRET"], os.environ["ADMIN_DB_PASSWORD"]]
admin_origin = os.environ["ADMIN_AUTH_ALLOWED_ORIGINS"]
public_origin = os.environ["AUTH_ALLOWED_ORIGINS"]
jar = {}
prefix = "admin/auth/"


def docker(*args, fixture=None, check=True):
    return subprocess.run(compose + list(args), env=os.environ | (fixture or {}),
                          check=check, text=True, capture_output=True)


def create_with_tty():
    master, slave = pty.openpty()
    process = subprocess.Popen(
        compose + ["run", "--rm", "provision", "create", email, "Operador sintético", "security_operator"],
        stdin=slave, stdout=slave, stderr=slave, close_fds=True
    )
    os.close(slave)
    output = b""
    deadline = time.monotonic() + 35
    first = second = False
    try:
        while time.monotonic() < deadline:
            if not select.select([master], [], [], 0.5)[0]:
                continue
            try:
                chunk = os.read(master, 4096)
            except OSError as error:
                if error.errno == errno.EIO:
                    break
                raise
            if not chunk:
                break
            output += chunk
            if b"Senha inicial: " in output and not first:
                os.write(master, (initial + "\n").encode())
                first = True
            if b"Repita a senha inicial: " in output and not second:
                os.write(master, (initial + "\n").encode())
                second = True
        assert process.wait(timeout=4) == 0, "Falha no provisionamento por terminal"
        raw = output.decode(errors="replace")
        assert initial not in raw, "Senha inicial ecoada"
        token = re.search(r"separadamente da senha\): ([A-Za-z0-9_-]{43})", raw)
        assert token, "Autorização inicial ausente"
        return token.group(1)
    finally:
        os.close(master)
        if process.poll() is None:
            process.kill()
            process.wait()


def request(server, path, *, method="GET", data=None, csrf=None, expected=200, override_origin=None, cookies=None):
    origin = admin_origin if server == admin_address else public_origin
    headers = {"Origin": override_origin or origin, "Content-Type": "application/json", "X-Capsule-Client": "web",
               "Cookie": "; ".join(f"{key}={value}" for key, value in (jar if cookies is None else cookies).items())}
    if csrf:
        headers["X-CSRF-Token"] = jar[csrf]
    connection = http.client.HTTPConnection(server, timeout=15)
    try:
        connection.request(method, "/api/v1/" + path, body=None if data is None else json.dumps(data), headers=headers)
        response = connection.getresponse()
        payload = response.read()
        assert response.status == expected, (path, response.status)
        if path.startswith("admin/") or path.startswith("auth/"):
            assert response.headers.get("Cache-Control") == "no-store", path
        for header in response.headers.get_all("Set-Cookie") or []:
            result = http.cookies.SimpleCookie()
            result.load(header)
            for name, cookie in result.items():
                jar[name] = cookie.value
                if cookie.value:
                    protected.append(cookie.value)
        return json.loads(payload) if payload else None
    finally:
        connection.close()


def admin(action, data=None, csrf=None, status=200, method="POST"):
    return request(admin_address, prefix + action, method=method, data=data, csrf=csrf, expected=status)


def totp(secret, offset=0):
    result = docker("exec", "-T", "-e", "RF010_SYNTHETIC_TOTP", "-e", "RF010_STEP", "api-internal", "bundle", "exec",
                    "ruby", "-rrotp", "-e", 'puts ROTP::TOTP.new(ENV.fetch("RF010_SYNTHETIC_TOTP")).at(Time.now.to_i + ENV.fetch("RF010_STEP").to_i)',
                    fixture={"RF010_SYNTHETIC_TOTP": secret, "RF010_STEP": str(offset)})
    return result.stdout.strip()


for server in (admin_address, public_address):
    assert request(server, "health/live") == {"status": "ok"}
    assert request(server, "health/ready") == {"status": "ok"}
request(public_address, prefix + "login", method="POST", data={"email": email, "password": initial}, expected=404)
request(admin_address, "auth/login", method="POST", data={"email": email, "password": initial}, expected=404)
request(admin_address, "registration/me", expected=404)
docker("exec", "-T", "app", "ruby", "-rsocket", "-e",
       'begin; Addrinfo.getaddrinfo("api-internal", 3000); abort("Rede administrativa compartilhada"); rescue SocketError; end')

token = create_with_tty()
protected.append(token)
assert admin("login", {"email": email, "password": initial}, status=202) == {"status": "provisioning_required"}
ctx = "capsule_admin_context_csrf_dev"
admin("me", status=401, method="GET")
setup = admin("provision/setup", {"provisioning_token": token, "password": chosen}, csrf=ctx, status=201)["setup"]
protected.extend([setup["secret"], setup["otpauth_uri"]])
pin = totp(setup["secret"])
protected.append(pin)
codes = admin("context/confirm", {"totp": pin}, csrf=ctx, status=201)["recovery_codes"]
protected.extend(codes)
assert len(set(codes)) == 10
admin("me", status=401, method="GET")
assert admin("login", {"email": email, "password": chosen}, status=202) == {"status": "mfa_required"}
advanced = totp(setup["secret"], 30)
protected.append(advanced)
admin("mfa", {"totp": advanced}, csrf=ctx)
assert admin("me", method="GET")["admin"]["email"] == email
request(public_address, "auth/me", expected=401, cookies={"capsule_session_dev": jar["capsule_admin_session_dev"]})

admin("session", csrf="capsule_admin_csrf_dev", status=204, method="DELETE")
admin("login", {"email": email, "password": chosen}, status=202)
assert admin("mfa", {"recovery_code": codes[0]}, csrf=ctx, status=202) == {"status": "authenticator_recovery"}
admin("me", status=401, method="GET")
repair = admin("context/setup", {}, csrf=ctx, status=201)["setup"]
protected.extend([repair["secret"], repair["otpauth_uri"]])
repair_pin = totp(repair["secret"])
protected.append(repair_pin)
new_codes = admin("context/confirm", {"totp": repair_pin}, csrf=ctx, status=201)["recovery_codes"]
protected.extend(new_codes)
admin("me", status=401, method="GET")
admin("login", {"email": email, "password": chosen}, status=202)
admin("mfa", {"recovery_code": codes[1]}, csrf=ctx, status=401)
repair_next = totp(repair["secret"], 30)
protected.append(repair_next)
admin("mfa", {"totp": repair_next}, csrf=ctx)
docker("run", "--rm", "--no-TTY", "provision", "disable", email)
admin("me", status=401, method="GET")
admin("login", {"email": email, "password": chosen}, status=401)

registration = {"name": "Cliente sintético", "adult_declared": True, "password": chosen,
                "emails": [client_email, f"alternativo-{tag}@example.invalid"], "whatsapp": "+12025550101"}
protected.extend(registration["emails"][1:])
created = request(public_address, "registration", method="POST", data=registration, expected=201)
assert created["registration"]["status"] == "pending_verification"
assert request(public_address, "registration/me")["registration"]["user_id"] == created["registration"]["user_id"]
request(admin_address, prefix + "me", expected=401, cookies={"capsule_admin_session_dev": jar["capsule_registration_session_dev"]})
challenge = request(public_address, "registration/verifications", method="POST",
                    data={"channel": "email", "contact_id": created["registration"]["contacts"]["emails"][0]["id"]},
                    csrf="capsule_registration_csrf_dev", expected=202)["verification"]["id"]
for _ in range(12):
    delivered = docker("run", "--rm", "--no-TTY", "-e", "RF010_CHALLENGE", "-e", "RAILS_LOG_LEVEL=warn", "migrate",
                       "bin/rails", "runner", 'row = ContactVerificationChallenge.find(ENV.fetch("RF010_CHALLENGE")); puts(row.delivered_at.present? && row.delivery_payload.nil?)',
                       fixture={"RF010_CHALLENGE": challenge}).stdout.strip()
    if delivered == "true":
        break
    time.sleep(1)
else:
    raise RuntimeError("Worker público não entregou o desafio")

for profile in ("", "combined", "admin"):
    result = docker("run", "--rm", "--no-TTY", "-e", f"API_PROFILE={profile}", "app",
                    "bundle", "exec", "ruby", "-rrack", "-e", 'Rack::Builder.parse_file("config.ru")', check=False)
    assert result.returncode != 0 and "ApiProfile::Invalid" in result.stderr, "Inicialização indevidamente permitida"

logs = docker("logs", "--no-color", "--since", os.environ["RF010_LOG_SINCE"], "app", "api-internal", "worker", "db").stdout
before = set(protected)
assert not any(value and value in logs for value in before), "Valor sintético protegido apareceu nos logs"
print("Perfis HTTP, redes, cookies, provisionamento por terminal, primeiro acesso, MFA, recuperação restrita, desabilitação, cadastro público e entrega do worker verificados.")
print("Logs em debug de API e PostgreSQL não expuseram os valores sintéticos do ensaio.")
