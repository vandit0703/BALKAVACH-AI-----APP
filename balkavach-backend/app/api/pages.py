"""Browser landing page for the password-reset email link.

The emailed link is ``PASSWORD_RESET_URL/?token=…`` (see ``app/integrations/email.py``). Point
``PASSWORD_RESET_URL`` at ``https://<api-host>/reset-password`` and this page completes the flow:
it reads the token from the URL, removes it from the address bar immediately, and submits the new
password to ``POST /api/v1/auth/password/reset`` (which consumes the single-use token and revokes
every session of the account).

Hardening: the token is never rendered into the HTML or logged by this route, responses are
``no-store`` with ``Referrer-Policy: no-referrer``, and a per-request nonce CSP allows only this
page's own script/style and same-origin requests.
"""

import json
import secrets

from fastapi import APIRouter, HTTPException
from fastapi.responses import HTMLResponse, JSONResponse

from app.api.legal_pages import router as legal_router
from app.core.config import settings

router = APIRouter(include_in_schema=False)
router.include_router(legal_router)

MIN_PASSWORD_LENGTH = 12

_STRINGS = {
	"en": {
		"title": "Reset your BALKAVACH password",
		"intro": "Choose a new password for your parent account.",
		"password": "New password",
		"confirm": "Confirm new password",
		"show": "Show",
		"hide": "Hide",
		"submit": "Save new password",
		"saving": "Saving…",
		"tooShort": "Use at least 12 characters.",
		"mismatch": "The two passwords do not match.",
		"missing": "This reset link is incomplete. Open the link from your email again, or request a new one in the app.",
		"invalid": "This reset link is invalid or has expired. Request a new one from the app.",
		"busy": "Too many attempts or the service is busy. Please try again in a few minutes.",
		"network": "Could not reach the server. Check your connection and try again.",
		"done": "Your password was changed. You have been signed out everywhere. Open the BALKAVACH app and sign in with the new password.",
	},
	"hi": {
		"title": "अपना BALKAVACH पासवर्ड रीसेट करें",
		"intro": "अपने पैरेंट खाते के लिए नया पासवर्ड चुनें।",
		"password": "नया पासवर्ड",
		"confirm": "नया पासवर्ड दोबारा लिखें",
		"show": "दिखाएँ",
		"hide": "छिपाएँ",
		"submit": "नया पासवर्ड सहेजें",
		"saving": "सहेजा जा रहा है…",
		"tooShort": "कम से कम 12 अक्षर रखें।",
		"mismatch": "दोनों पासवर्ड एक जैसे नहीं हैं।",
		"missing": "यह रीसेट लिंक अधूरा है। अपने ईमेल से लिंक फिर खोलें, या ऐप में नया लिंक मँगवाएँ।",
		"invalid": "यह रीसेट लिंक अमान्य है या समाप्त हो चुका है। ऐप से नया लिंक मँगवाएँ।",
		"busy": "बहुत अधिक प्रयास हुए हैं या सेवा व्यस्त है। कुछ मिनट बाद फिर कोशिश करें।",
		"network": "सर्वर तक नहीं पहुँच सके। अपना कनेक्शन जाँचें और फिर कोशिश करें।",
		"done": "आपका पासवर्ड बदल गया है और आप हर जगह साइन आउट हो गए हैं। BALKAVACH ऐप खोलकर नए पासवर्ड से साइन इन करें।",
	},
	"gu": {
		"title": "તમારો BALKAVACH પાસવર્ડ રીસેટ કરો",
		"intro": "તમારા પેરેન્ટ એકાઉન્ટ માટે નવો પાસવર્ડ પસંદ કરો.",
		"password": "નવો પાસવર્ડ",
		"confirm": "નવો પાસવર્ડ ફરી લખો",
		"show": "બતાવો",
		"hide": "છુપાવો",
		"submit": "નવો પાસવર્ડ સાચવો",
		"saving": "સાચવી રહ્યા છીએ…",
		"tooShort": "ઓછામાં ઓછા 12 અક્ષરો રાખો.",
		"mismatch": "બંને પાસવર્ડ સરખા નથી.",
		"missing": "આ રીસેટ લિંક અધૂરી છે. તમારા ઇમેઇલમાંથી લિંક ફરી ખોલો, અથવા એપમાં નવી લિંક મંગાવો.",
		"invalid": "આ રીસેટ લિંક અમાન્ય છે અથવા સમાપ્ત થઈ ગઈ છે. એપમાંથી નવી લિંક મંગાવો.",
		"busy": "ઘણા પ્રયાસો થયા છે અથવા સેવા વ્યસ્ત છે. થોડી મિનિટો પછી ફરી પ્રયાસ કરો.",
		"network": "સર્વર સુધી પહોંચી શકાયું નથી. તમારું કનેક્શન તપાસો અને ફરી પ્રયાસ કરો.",
		"done": "તમારો પાસવર્ડ બદલાઈ ગયો છે અને તમે બધે સાઇન આઉટ થઈ ગયા છો. BALKAVACH એપ ખોલીને નવા પાસવર્ડથી સાઇન ઇન કરો.",
	},
}

_PAGE = """<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex,nofollow">
<title>BALKAVACH</title>
<style nonce="__NONCE__">
:root{color-scheme:light dark;--bg:#f6f7fb;--fg:#1c1b1f;--card:#fff;--accent:#5b4bd5;--err:#b3261e;--ok:#146c2e;--line:#c9c5d0}
@media (prefers-color-scheme:dark){:root{--bg:#121316;--fg:#e6e1e5;--card:#1d1b20;--accent:#b8b0ff;--err:#f2b8b5;--ok:#8fd9a0;--line:#49454f}}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--fg);font:16px/1.5 system-ui,sans-serif;display:flex;min-height:100vh;align-items:center;justify-content:center;padding:16px}
main{width:100%;max-width:440px;background:var(--card);border-radius:20px;padding:28px 24px;box-shadow:0 2px 14px rgba(0,0,0,.12)}
h1{font-size:1.35rem;margin:0 0 4px}p{margin:0 0 16px}label{display:block;font-weight:600;margin:14px 0 6px}
.row{display:flex;gap:8px}input{flex:1;min-width:0;font:inherit;padding:12px;border:1px solid var(--line);border-radius:12px;background:transparent;color:inherit}
button{font:inherit;border-radius:12px;border:0;padding:12px 16px;cursor:pointer;min-height:48px}
#submit{width:100%;margin-top:20px;background:var(--accent);color:#fff;font-weight:700}
#submit:disabled{opacity:.6;cursor:default}.toggle{background:transparent;border:1px solid var(--line);color:inherit;min-height:48px}
#message{margin-top:16px;font-weight:600}#message.err{color:var(--err)}#message.ok{color:var(--ok)}
</style>
</head>
<body>
<main>
<h1 id="title"></h1>
<p id="intro"></p>
<form id="form" novalidate autocomplete="off">
<label for="password" id="lblPassword"></label>
<div class="row"><input id="password" type="password" autocomplete="new-password" minlength="12" maxlength="128" required>
<button type="button" class="toggle" id="toggle1"></button></div>
<label for="confirm" id="lblConfirm"></label>
<div class="row"><input id="confirm" type="password" autocomplete="new-password" minlength="12" maxlength="128" required>
<button type="button" class="toggle" id="toggle2"></button></div>
<button id="submit" type="submit"></button>
</form>
<div id="message" role="alert" aria-live="polite"></div>
</main>
<script nonce="__NONCE__">
(function(){
var STRINGS=__STRINGS__;
var params=new URLSearchParams(location.search);
var lang=(params.get('lang')||navigator.language||'en').slice(0,2).toLowerCase();
var t=STRINGS[lang]||STRINGS.en;
document.documentElement.lang=STRINGS[lang]?lang:'en';
var token=params.get('token')||'';
// Remove the single-use token from the address bar/history right away.
if(token&&history.replaceState){history.replaceState(null,'',location.pathname)}
function $(id){return document.getElementById(id)}
$('title').textContent=t.title;document.title=t.title;$('intro').textContent=t.intro;
$('lblPassword').textContent=t.password;$('lblConfirm').textContent=t.confirm;$('submit').textContent=t.submit;
function wire(btn,input){btn.textContent=t.show;btn.setAttribute('aria-label',t.show);
btn.addEventListener('click',function(){var show=input.type==='password';input.type=show?'text':'password';
btn.textContent=show?t.hide:t.show;btn.setAttribute('aria-label',show?t.hide:t.show)})}
wire($('toggle1'),$('password'));wire($('toggle2'),$('confirm'));
function say(text,kind){var m=$('message');m.textContent=text;m.className=kind||''}
if(!token){say(t.missing,'err');$('submit').disabled=true}
$('form').addEventListener('submit',function(e){
e.preventDefault();if(!token)return;
var p=$('password').value,c=$('confirm').value;
if(p.length<__MIN__){say(t.tooShort,'err');return}
if(p!==c){say(t.mismatch,'err');return}
$('submit').disabled=true;$('submit').textContent=t.saving;say('');
fetch('/api/v1/auth/password/reset',{method:'POST',headers:{'Content-Type':'application/json'},
credentials:'omit',cache:'no-store',body:JSON.stringify({token:token,password:p})})
.then(function(r){
if(r.status===204){token='';$('form').hidden=true;say(t.done,'ok');return}
$('submit').disabled=false;$('submit').textContent=t.submit;
if(r.status===400){token='';say(t.invalid,'err');$('submit').disabled=true}
else if(r.status===422){say(t.tooShort,'err')}
else{say(t.busy,'err')}
}).catch(function(){$('submit').disabled=false;$('submit').textContent=t.submit;say(t.network,'err')});
});
})();
</script>
</body>
</html>
"""


def _headers(nonce: str) -> dict[str, str]:
	return {
		"Cache-Control": "no-store",
		"Pragma": "no-cache",
		"Referrer-Policy": "no-referrer",
		"X-Content-Type-Options": "nosniff",
		"X-Frame-Options": "DENY",
		"Content-Security-Policy": (
			"default-src 'none'; "
			f"script-src 'nonce-{nonce}'; style-src 'nonce-{nonce}'; "
			"connect-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'"
		),
	}


def render_reset_page() -> tuple[str, str]:
	nonce = secrets.token_urlsafe(16)
	html = (
		_PAGE.replace("__NONCE__", nonce)
		.replace("__MIN__", str(MIN_PASSWORD_LENGTH))
		.replace("__STRINGS__", json.dumps(_STRINGS, ensure_ascii=False).replace("</", "<\\/"))
	)
	return html, nonce


@router.get("/reset-password", response_class=HTMLResponse)
@router.get("/reset-password/", response_class=HTMLResponse)
def reset_password_page() -> HTMLResponse:
	html, nonce = render_reset_page()
	return HTMLResponse(content=html, headers=_headers(nonce))


_PIN_RESET_PAGE = """<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex,nofollow">
<title>Reset BALKAVACH Parent PIN</title>
<style nonce="__NONCE__">
:root{color-scheme:light dark;--bg:#f6f7fb;--fg:#1c1b1f;--card:#fff;--accent:#146b58;--ok:#146c2e;--err:#b3261e;--line:#c9c5d0}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--fg);font:16px/1.5 system-ui,sans-serif;display:flex;min-height:100vh;align-items:center;justify-content:center;padding:16px}
main{width:100%;max-width:420px;background:var(--card);border-radius:16px;padding:28px 24px;box-shadow:0 2px 14px rgba(0,0,0,.12)}
h1{font-size:1.4rem;margin:0 0 16px}label{display:block;font-weight:700;margin:12px 0 6px}input{width:100%;font:inherit;padding:12px;border:1px solid var(--line);border-radius:10px;background:transparent;color:inherit}
button{width:100%;font:inherit;border:0;border-radius:10px;padding:12px 16px;cursor:pointer;min-height:48px;font-weight:700;margin-top:16px;background:var(--accent);color:#fff}button:disabled{opacity:.6;cursor:default}
#message{margin-top:16px;font-weight:700}#message.ok{color:var(--ok)}#message.err{color:var(--err)}
</style>
</head>
<body><main>
<h1>Reset your Parent PIN</h1>
<form id="form" novalidate autocomplete="off">
<label for="pin">New 6-digit PIN</label><input id="pin" type="password" inputmode="numeric" pattern="[0-9]{6}" minlength="6" maxlength="6" required autocomplete="new-password">
<label for="confirm">Confirm PIN</label><input id="confirm" type="password" inputmode="numeric" pattern="[0-9]{6}" minlength="6" maxlength="6" required autocomplete="new-password">
<button id="submit" type="submit">Reset PIN</button>
</form>
<div id="message" role="alert" aria-live="polite"></div>
</main>
<script nonce="__NONCE__">
(function(){
var params=new URLSearchParams(location.search);var token=params.get('token')||'';
if(token&&history.replaceState){history.replaceState(null,'',location.pathname)}
var pin=document.getElementById('pin'),confirm=document.getElementById('confirm'),submit=document.getElementById('submit'),message=document.getElementById('message');
function say(text,kind){message.textContent=text;message.className=kind||''}
if(token.length<20)token='';if(!token){say('This PIN reset link is invalid or expired.','err');submit.disabled=true}
function valid(value){return /^[0-9]{6}$/.test(value)}
document.getElementById('form').addEventListener('submit',function(e){e.preventDefault();
if(!token)return;if(!valid(pin.value)||!valid(confirm.value)){say('Enter exactly six digits in both fields.','err');return}if(pin.value!==confirm.value){say('PINs do not match. Try again.','err');return}
submit.disabled=true;say('');fetch('/api/v1/auth/parent-pin/reset',{method:'POST',headers:{'Content-Type':'application/json'},credentials:'omit',cache:'no-store',body:JSON.stringify({token:token,pin:pin.value})}).then(function(r){
if(r.status===204){token='';document.getElementById('form').hidden=true;say('Parent PIN reset successfully.','ok');return}submit.disabled=false;if(r.status===422){say('This PIN is too easy to guess. Choose a different one.','err')}else if(r.status===400){say('This PIN reset link is invalid or expired.','err');token=''}else{say('Too many attempts or service busy. Please try again later.','err')}
}).catch(function(){submit.disabled=false;say('Network error. Please try again.','err')});
});
})();
</script>
</body>
</html>
"""


def render_parent_pin_reset_page() -> tuple[str, str]:
	nonce = secrets.token_urlsafe(16)
	return _PIN_RESET_PAGE.replace("__NONCE__", nonce), nonce


@router.get("/parent-pin/reset", response_class=HTMLResponse)
@router.get("/parent-pin/reset/", response_class=HTMLResponse)
def parent_pin_reset_page() -> HTMLResponse:
	html, nonce = render_parent_pin_reset_page()
	return HTMLResponse(content=html, headers=_headers(nonce))


_DELETE_PAGE = """<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex,nofollow">
<title>Delete BALKAVACH Account</title>
<style nonce="__NONCE__">
:root{color-scheme:light dark;--bg:#f6f7fb;--fg:#1c1b1f;--card:#fff;--accent:#b3261e;--ok:#146c2e;--err:#b3261e;--line:#c9c5d0;--muted:#5f5b66}
@media (prefers-color-scheme:dark){:root{--bg:#121316;--fg:#e6e1e5;--card:#1d1b20;--accent:#f2b8b5;--ok:#8fd9a0;--err:#f2b8b5;--line:#49454f;--muted:#cac4d0}}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--fg);font:16px/1.5 system-ui,sans-serif;display:flex;min-height:100vh;align-items:center;justify-content:center;padding:16px}
main{width:100%;max-width:520px;background:var(--card);border-radius:20px;padding:28px 24px;box-shadow:0 2px 14px rgba(0,0,0,.12)}
h1{font-size:1.4rem;margin:0 0 8px}h2{font-size:1.05rem;margin:18px 0 6px}p,li{margin:0 0 8px;color:var(--fg)}
ul{padding-left:20px;margin:0 0 12px}.muted{font-size:.9rem;color:var(--muted)}
label{display:block;font-weight:600;margin:14px 0 6px}
input[type=email],input[type=text]{width:100%;font:inherit;padding:12px;border:1px solid var(--line);border-radius:12px;background:transparent;color:inherit}
.check{display:flex;gap:10px;align-items:flex-start;margin:14px 0;font-weight:400}
.check input{margin-top:4px;min-width:18px;min-height:18px}
button{width:100%;font:inherit;border-radius:12px;border:0;padding:12px 16px;cursor:pointer;min-height:48px;font-weight:700;margin-top:12px;background:var(--accent);color:#fff}
@media (prefers-color-scheme:dark){button{color:#1c1b1f}}
button.secondary{background:transparent;border:1px solid var(--line);color:inherit}
button:disabled{opacity:.6;cursor:default}
#msg{margin-top:16px;font-weight:600}#msg.ok{color:var(--ok)}#msg.err{color:var(--err)}
footer{margin-top:20px;padding-top:12px;border-top:1px solid var(--line);font-size:.9rem}
</style>
</head>
<body>
<main>
<h1>Delete your BALKAVACH parent account</h1>
<p>Request permanent deletion of your BALKAVACH parent account without signing in to the app.</p>
<h2>What will be deleted</h2>
<ul>
<li>Your parent account, active sign-in sessions, and push notification tokens.</li>
<li>If you are the only active parent in a family: the family, child profiles, missions, progress, and uploaded task-proof photos.</li>
</ul>
<h2>Exceptions and processing notes</h2>
<ul>
<li><strong>Shared families:</strong> If another active parent remains in a family, that family and its children are preserved for the remaining parent; your account is removed or irreversibly anonymized where required for record integrity.</li>
<li><strong>Photo storage cleanup:</strong> Database records are removed when your request is confirmed. If external file storage is temporarily unavailable, remaining photo cleanup is queued for retry rather than reported as complete.</li>
<li><strong>Retained records:</strong> A minimal deletion receipt (UUIDs and counts only, no names or emails) is retained for auditability. Database backups and server logs expire according to operator retention schedules.</li>
</ul>
<form id="req-form">
<label for="email">Parent email address</label>
<input id="email" type="email" autocomplete="email" required placeholder="parent@example.com">
<button id="send-otp" type="submit" class="secondary">Send verification code</button>
</form>
<form id="conf-form" hidden>
<label for="otp">6-digit verification code</label>
<input id="otp" type="text" inputmode="numeric" pattern="[0-9]{6}" maxlength="6" required placeholder="123456">
<label class="check"><input id="confirm" type="checkbox" required><span>I understand this permanently deletes my account and eligible family data, and cannot be undone.</span></label>
<button id="submit-del" type="submit">Permanently delete account</button>
</form>
<p id="msg" role="status" aria-live="polite"></p>
<footer>
<a href="/privacy-policy" target="_blank" rel="noopener noreferrer">Privacy Policy</a>
&middot; Contact: <a href="mailto:hello@balkavach.tech">hello@balkavach.tech</a>
</footer>
</main>
<script nonce="__NONCE__">
(function(){
var $=function(id){return document.getElementById(id)};
var say=function(text,cls){var m=$('msg');m.textContent=text;m.className=cls||''};
$('req-form').addEventListener('submit',function(e){
e.preventDefault();
var email=$('email').value.trim();
if(!email)return;
$('send-otp').disabled=true;
fetch('/api/v1/auth/account/delete-request',{method:'POST',headers:{'Content-Type':'application/json'},
credentials:'omit',cache:'no-store',body:JSON.stringify({email:email})})
.then(function(r){
$('send-otp').disabled=false;
if(r.status===202){$('conf-form').hidden=false;say('If an account exists for that email, a verification code has been sent.','ok');return}
say('Service is temporarily busy. Please try again shortly.','err');
}).catch(function(){$('send-otp').disabled=false;say('Network error. Please try again.','err')});
});
$('conf-form').addEventListener('submit',function(e){
e.preventDefault();
var email=$('email').value.trim();
var otp=$('otp').value.trim();
var confirm=$('confirm').checked;
if(!confirm){say('Please check the confirmation box first.','err');return}
$('submit-del').disabled=true;
fetch('/api/v1/auth/account/delete-confirm',{method:'POST',headers:{'Content-Type':'application/json'},
credentials:'omit',cache:'no-store',body:JSON.stringify({email:email,otp:otp,confirm:true})})
.then(function(r){
if(r.status===204){$('req-form').hidden=true;$('conf-form').hidden=true;say('Your account deletion request has been completed.','ok');return}
$('submit-del').disabled=false;
if(r.status===503){$('req-form').hidden=true;$('conf-form').hidden=true;say('Your account records were removed, but some stored photo cleanup is still pending retry.','err');return}
if(r.status===400||r.status===422){say('The verification code is invalid or has expired.','err');return}
say('Too many attempts or service busy. Please try again later.','err');
}).catch(function(){$('submit-del').disabled=false;say('Network error. Please try again.','err')});
});
})();
</script>
</body>
</html>
"""


def render_delete_account_page() -> tuple[str, str]:
	nonce = secrets.token_urlsafe(16)
	return _DELETE_PAGE.replace("__NONCE__", nonce), nonce


@router.get("/delete-account", response_class=HTMLResponse)
@router.get("/delete-account/", response_class=HTMLResponse)
def delete_account_page() -> HTMLResponse:
	html, nonce = render_delete_account_page()
	return HTMLResponse(content=html, headers=_headers(nonce))


@router.get("/.well-known/assetlinks.json", response_class=JSONResponse)
def android_asset_links() -> JSONResponse:
	"""Android App Links verification manifest (populated from ANDROID_ASSETLINKS_SHA256)."""
	fingerprints = [fp.strip() for fp in settings.android_assetlinks_sha256 if fp.strip()]
	if not fingerprints:
		raise HTTPException(status_code=404, detail="Android App Links not configured")
	payload = [
		{
			"relation": ["delegate_permission/common.handle_all_urls"],
			"target": {
				"namespace": "android_app",
				"package_name": settings.android_package_name,
				"sha256_cert_fingerprints": fingerprints,
			},
		}
	]
	return JSONResponse(
		content=payload,
		headers={"Cache-Control": "public, max-age=3600", "X-Content-Type-Options": "nosniff"},
	)
