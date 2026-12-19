"""Wakanda Relay milestone 1: persistent simulated emergency messages."""
import os
import sqlite3
from contextlib import asynccontextmanager, contextmanager
from datetime import datetime, timezone
from pathlib import Path
from typing import Literal
from uuid import uuid4

from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field, field_validator

DATABASE = Path(os.environ.get("WAKANDA_DB", Path(__file__).parent / "wakanda.db"))
UNIVERSES = ("Wakanda", "Stark", "Sanctuary", "Nexus", "Asgard")


@contextmanager
def connect():
    connection = sqlite3.connect(DATABASE, timeout=5)
    connection.row_factory = sqlite3.Row
    try:
        with connection:
            yield connection
    finally:
        connection.close()


@asynccontextmanager
async def lifespan(_app):
    DATABASE.parent.mkdir(parents=True, exist_ok=True)
    with connect() as db:
        db.execute("""CREATE TABLE IF NOT EXISTS messages (
            id TEXT PRIMARY KEY, source TEXT NOT NULL, destination TEXT NOT NULL,
            priority TEXT NOT NULL, body TEXT NOT NULL, status TEXT NOT NULL,
            created_at TEXT NOT NULL, acknowledged_at TEXT
        )""")
        if db.execute('PRAGMA user_version').fetchone()[0]==0:
            db.execute('PRAGMA secure_delete=ON')
            for row in db.execute('SELECT id,body FROM messages').fetchall():
                db.execute('UPDATE messages SET body=? WHERE id=?',(cipher.encrypt(row['body'].encode()),row['id']))
            db.execute('PRAGMA user_version=1')
        columns={r[1] for r in db.execute('PRAGMA table_info(messages)')}
        if 'reason' not in columns:
            db.execute("ALTER TABLE messages ADD COLUMN reason TEXT DEFAULT ''")
        if 'route' not in columns:
            db.execute("ALTER TABLE messages ADD COLUMN route TEXT DEFAULT '[]'")
            db.execute('ALTER TABLE messages ADD COLUMN attempts INTEGER DEFAULT 0')
        db.execute('CREATE TABLE IF NOT EXISTS simulation(mode TEXT)')
        db.execute("INSERT INTO simulation SELECT 'Normal' WHERE NOT EXISTS(SELECT 1 FROM simulation)")
    yield


app = FastAPI(title="Wakanda Relay", version="0.1.0", lifespan=lifespan)
import base64, secrets, hashlib
from cryptography.fernet import Fernet
from fastapi.responses import Response

folder=DATABASE.parent/'.relay'
folder.mkdir(mode=0o700,exist_ok=True)
def secret(name,generate):
    file=folder/name
    if not file.exists():
        with file.open('xb') as f:
            f.write(generate())
    return file.read_bytes()

key_material=os.environ.get('WAKANDA_ENCRYPTION_SECRET')
cipher=Fernet(base64.urlsafe_b64encode(hashlib.sha256(key_material.encode()).digest()) if key_material else secret('key',Fernet.generate_key))
password=os.environ.get('WAKANDA_PASSWORD') or secret('password',lambda:secrets.token_urlsafe(18).encode()).decode()
expected='Basic '+base64.b64encode(('operator:'+password).encode()).decode()

@app.middleware('http')
async def guard(request,call_next):
    if request.url.path == '/health':
        return await call_next(request)
    if not secrets.compare_digest(request.headers.get('authorization','').encode(),expected.encode()):
        return Response(status_code=401,headers={'WWW-Authenticate':'Basic realm="Wakanda Relay"'})
    if request.method=='POST' and request.headers.get('origin',str(request.base_url).rstrip('/')) != os.environ.get('WAKANDA_PUBLIC_ORIGIN',str(request.base_url).rstrip('/')):
        return Response(status_code=403)
    response=await call_next(request)
    response.headers['Cache-Control']='no-store'
    return response

class MessageCreate(BaseModel):
    source: str
    destination: str
    priority: Literal["normal", "high", "critical"] = "normal"
    body: str = Field(min_length=1, max_length=1000)

    @field_validator("source", "destination")
    @classmethod
    def universe_known(cls, value):
        if value not in UNIVERSES:
            raise ValueError("Unknown universe")
        return value

    @field_validator("body")
    @classmethod
    def body_not_blank(cls, value):
        value = value.strip()
        if not value:
            raise ValueError("Message cannot be blank")
        return value


def now():
    return datetime.now(timezone.utc).isoformat()


@app.get("/health")
def health():
    return {"status": "ok", "simulation": True}


@app.get("/universes")
def universes():
    return list(UNIVERSES)


import json
import random
import networkx as nx
from sklearn.ensemble import IsolationForest
from fastapi.staticfiles import StaticFiles

rng = random.Random(42)
model = IsolationForest(random_state=42, contamination=.01).fit(
    [[rng.uniform(10,60),rng.uniform(0,4)] for _ in range(1500)])
edges = [(0,1,18),(1,2,22),(0,3,56),(3,2,50),(3,4,30),(4,2,35)]
modes = ['Normal','Interference','Link down','Blackout']

import time
from cryptography.fernet import InvalidToken

def network(mode):
    sample=random.Random(int(time.time()/2))
    graph = nx.Graph()
    graph.add_nodes_from(UNIVERSES)
    links = []
    for i,(a,b,ms) in enumerate(edges):
        online = not (i==0 and mode=='Link down' or a==0 and mode=='Blackout')
        ms+=sample.randint(-2,2)
        loss=round(sample.uniform(.6,1.4),1)
        if i==0 and mode=='Interference':
            ms,loss = sample.randint(61,64),round(sample.uniform(6,7),1)
        bad = bool(online and model.predict([[ms,loss]])[0]<0)
        cost = ms+2*loss+100*bad
        if online:
            graph.add_edge(UNIVERSES[a],UNIVERSES[b],weight=cost)
        links.append(dict(a=a,b=b,ms=ms,loss=loss,online=online,bad=bad,cost=cost))
    return graph,links



def attempt(db,row,mode):
    graph,links=network(mode)
    try:
        route = nx.shortest_path(graph,row['source'],row['destination'],weight='weight')
    except nx.NetworkXNoPath:
        route = []
    reason='No connected path. Stored for automatic retry.'
    if route:
        cost=nx.path_weight(graph,route,'weight')
        reason=f'Lowest route cost {cost:.1f} • {len(route)-1} hops. '
        reason+=f'{sum(l["bad"] for l in links)} ML penalties (+100 each), {sum(not l["online"] for l in links)} offline links excluded.'
    db.execute('UPDATE messages SET reason=? WHERE id=?',(reason,row['id']))
    db.execute('UPDATE messages SET status=?,route=?,attempts=attempts+1 WHERE id=?',
               ('received' if route else 'queued',json.dumps(route),row['id']))

def current(db):
    return db.execute('SELECT mode FROM simulation').fetchone()[0]

def unpack(row):
    try:
        body=cipher.decrypt(row['body']).decode()
        valid=True
    except InvalidToken:
        valid=False
        body='Integrity failure • content blocked'
    return dict(dict(row),body=body,valid=valid,route=json.loads(row['route']))

@app.post('/verify/{mid}')
def verify(mid:str):
    with connect() as db:
        row=db.execute('SELECT * FROM messages WHERE id=?',(mid,)).fetchone()
        if not row or not unpack(row)['valid']: raise HTTPException(409,'Invalid message')
        copy=bytearray(row['body'])
        copy[24]^=1
        try:
            cipher.decrypt(bytes(copy))
        except InvalidToken:
            return {'blocked':True}
        return {'blocked':False}

@app.post('/network/{mode}')
def change(mode:str):
    if mode not in modes:
        raise HTTPException(422,'Unknown mode')
    with connect() as db:
        db.execute('UPDATE simulation SET mode=?',(mode,))
        for row in db.execute("""SELECT * FROM messages WHERE status='queued'
          ORDER BY CASE priority WHEN 'critical' THEN 0 WHEN 'high' THEN 1 ELSE 2 END, created_at""").fetchall():
            attempt(db,row,mode)
    return {'mode':mode}

@app.get('/network')
def snapshot():
    with connect() as db:
        mode=current(db)
        return dict(mode=mode,links=network(mode)[1],messages=[unpack(r) for r in db.execute('SELECT * FROM messages ORDER BY created_at DESC')])

@app.post('/messages',status_code=201)
def send_message(message:MessageCreate):
    if message.source==message.destination:
        raise HTTPException(422,'Choose different endpoints')
    mid=str(uuid4())
    with connect() as db:
        db.execute("""INSERT INTO messages(id,source,destination,priority,body,status,created_at)
          VALUES(?,?,?,?,?,'queued',?)""",(mid,message.source,message.destination,message.priority,cipher.encrypt(message.body.encode()),now()))
        attempt(db,dict(message.model_dump(),id=mid),current(db))
        return unpack(db.execute('SELECT * FROM messages WHERE id=?',(mid,)).fetchone())

@app.get('/messages')
def messages(destination:str|None=None):
    if destination and destination not in UNIVERSES:
        raise HTTPException(422,'Unknown destination')
    return [m for m in snapshot()['messages'] if destination is None or
            (m['destination']==destination and m['status']!='queued')]

@app.post('/messages/{mid}/acknowledge')
def acknowledge(mid:str):
    with connect() as db:
        db.execute("""UPDATE messages SET status='delivered', acknowledged_at=COALESCE(acknowledged_at,?)
            WHERE id=? AND status!='queued'""",(now(),mid))
        row=db.execute('SELECT * FROM messages WHERE id=?',(mid,)).fetchone()
        if not row: raise HTTPException(404,'Unknown message')
        if not unpack(row)['valid']: raise HTTPException(409,'Invalid message')
        if row['status']=='queued': raise HTTPException(409,'Still queued')
        return unpack(row)

web=Path(__file__).resolve().parents[1]/'mobile/build/web'
if web.exists():
    app.mount('/',StaticFiles(directory=web,html=True))
