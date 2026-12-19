from playwright.sync_api import sync_playwright
from pathlib import Path
import base64,hashlib
from cryptography import x509
from cryptography.hazmat.primitives.serialization import Encoding,PublicFormat
folder=Path('backend/.relay')
key=x509.load_pem_x509_certificate((folder/'cert.pem').read_bytes()).public_key().public_bytes(Encoding.DER,PublicFormat.SubjectPublicKeyInfo)
pin=base64.b64encode(hashlib.sha256(key).digest()).decode()
with sync_playwright() as pw:
 b=pw.chromium.launch(channel='chrome',args=['--ignore-certificate-errors-spki-list='+pin,'--enable-unsafe-swiftshader'])
 p=b.new_page(viewport={'width':1280,'height':980},http_credentials=dict(username='operator',password=(folder/'password').read_text(),origin='https://127.0.0.1:8443'))
 p.set_default_timeout(5500)
 p.on('pageerror',lambda e:print(str(e)[:160]))
 p.goto('https://127.0.0.1:8443')
 p.locator('flt-semantics-placeholder').evaluate('el=>el.click()',timeout=15000)
 p.wait_for_timeout(2200)
 def click(t):
  p.get_by_text(t,exact=True).first.click()
  p.wait_for_timeout(450)
 for i,x in enumerate([100,207,317,420]):
  p.mouse.move(500,300);p.mouse.wheel(0,-4000);p.wait_for_timeout(400)
  p.mouse.click(x,133);p.wait_for_timeout(800)
  p.locator('textarea').first.click()
  p.wait_for_timeout(550)
  p.keyboard.press('Meta+a')
  p.wait_for_timeout(150)
  message=['Evacuate sector 8','Signal fading','Switch to backup','Rescue team isolated'][i]
  p.keyboard.type(message,delay=65)
  p.wait_for_timeout(450)
  with p.expect_response(lambda r:r.url.endswith('/messages')) as sent:click('Send message')
  m=sent.value.json()
  assert m['body']==message, m['body']
  print(i,m['route'],m['status'],m['reason'])
  assert m['route']==[['Wakanda','Stark','Sanctuary'],['Wakanda','Nexus','Sanctuary'],['Wakanda','Nexus','Sanctuary'],[]][i]
  if i==3:
   assert m['status']=='queued'
   p.mouse.click(100,133);p.wait_for_timeout(850)
  click('Receiver')
  with p.expect_response(lambda r:'/verify/' in r.url) as v:click('Test integrity')
  assert v.value.json()['blocked']
  with p.expect_response(lambda r:r.url.endswith('/acknowledge')) as ack:click('Acknowledge receipt')
  a=ack.value.json()
  assert a['id']==m['id'] and a['status']=='delivered' and a['attempts']==(2 if i==3 else 1)
  print('Verified',i)
  click('Sender')
