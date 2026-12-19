import os
import tempfile
import unittest
from pathlib import Path

from fastapi.testclient import TestClient

TEMP = tempfile.TemporaryDirectory()
os.environ["WAKANDA_DB"] = str(Path(TEMP.name) / "test.db")
from main import app,expected,connect  # noqa: E402


class MessageFlowTest(unittest.TestCase):
    def test_send_receive_acknowledge_and_persist(self):
        with TestClient(app,headers={"Authorization":expected}) as client:
            response = client.post("/messages", json={"source": "Wakanda", "destination": "Sanctuary", "priority": "critical", "body": "Medical supplies needed"})
            self.assertEqual(response.status_code, 201)
            message = response.json()
            self.assertEqual(message["status"], "received")
            self.assertEqual(len(client.get("/messages", params={"destination": "Sanctuary"}).json()), 1)
            self.assertEqual(client.get("/messages", params={"destination": "Asgard"}).json(), [])
            ack = client.post(f"/messages/{message['id']}/acknowledge").json()
            self.assertEqual(ack["status"], "delivered")
            self.assertEqual(client.post(f"/messages/{message['id']}/acknowledge").json()["acknowledged_at"], ack["acknowledged_at"])
        with TestClient(app,headers={"Authorization":expected}) as client:
            self.assertEqual(client.get("/messages").json()[0]["status"], "delivered")

    def test_validation_and_missing_message(self):
        with TestClient(app,headers={"Authorization":expected}) as client:
            for payload in [
                {"source": "Wakanda", "destination": "Wakanda", "body": "hello"},
                {"source": "Wakanda", "destination": "Sanctuary", "body": "   "},
                {"source": "Unknown", "destination": "Sanctuary", "body": "hello"},
            ]:
                self.assertEqual(client.post("/messages", json=payload).status_code, 422)
            self.assertEqual(client.post("/messages/missing/acknowledge").status_code, 404)




class Routing(unittest.TestCase):
    def test_auth(self):
        with TestClient(app) as c:
            self.assertEqual(c.get('/network').status_code,401)
            self.assertEqual(c.post('/network/Blackout').status_code,401)
        with connect() as db:
            self.assertNotIn(b'Medical supplies',db.execute('SELECT body FROM messages').fetchone()[0])

    def test_scenarios(self):
        with TestClient(app,headers={"Authorization":expected}) as c:
            for mode,via in [('Normal','Stark'),('Interference','Nexus'),('Link down','Nexus'),('Blackout',None)]:
                c.post('/network/'+mode)
                m=c.post('/messages',json=dict(source='Wakanda',destination='Sanctuary',body='SOS')).json()
                if via:
                    self.assertEqual(m['route'][1],via)
                else:
                    self.assertEqual(m['status'],'queued')
                    self.assertEqual(c.post('/messages/'+m['id']+'/acknowledge').status_code,409)
            c.post('/network/Normal')
            restored=c.get('/messages').json()[0]
            self.assertEqual(restored['attempts'],2)
            self.assertEqual(restored['status'],'received')
            self.assertTrue(c.post('/verify/'+restored['id']).json()['blocked'])
            self.assertEqual(c.post('/messages/'+restored['id']+'/acknowledge').json()['status'],'delivered')
