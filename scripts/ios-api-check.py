#!/usr/bin/env python3
"""Replays the iOS app's backend calls (ios/GazeTrace/Services/BackendClient.swift) against a
deployed environment: fetch backend-config.json, sign up/in a throwaway user, insert a
'truedepth' session (ios/fixtures/ios-session.json), list it, read it back, delete it.
Usage: CHECK_PASSWORD=... [CHECK_EMAIL=...] python3 scripts/ios-api-check.py https://preview-...amplify.app"""
import json, os, sys, time, urllib.request, http.cookiejar

site = sys.argv[1].rstrip('/')
pw = os.environ['CHECK_PASSWORD']
jar = http.cookiejar.CookieJar()
op = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(jar))

def call(url, method='GET', body=None, headers=None):
    req = urllib.request.Request(url, method=method, data=json.dumps(body).encode() if body is not None else None)
    for k, v in (headers or {}).items(): req.add_header(k, v)
    if body is not None: req.add_header('Content-Type', 'application/json')
    try:
        with op.open(req) as r: return r.status, json.loads(r.read() or b'null')
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode()[:200]

st, cfg = call(site + '/backend-config.json')
print('backend-config.json', st, 'url' in cfg and 'publishableKey' in cfg)
api, key = cfg['url'], cfg['publishableKey']
H = {'apikey': key, 'Origin': site, 'Accept': 'application/json'}
email = os.environ.get('CHECK_EMAIL')  # reuse an existing throwaway test user if given
if not email:
    email = f'ios-check+{int(time.time())}@example.com'
    st, _ = call(api + '/auth/sign-up/email', 'POST', {'email': email, 'password': pw, 'name': 'iOS check'}, H); print('sign-up', st)
st, _ = call(api + '/auth/sign-in/email', 'POST', {'email': email, 'password': pw}, H); print('sign-in', st)
st, sess = call(api + '/auth/get-session', headers=H); print('get-session', st, bool(sess and sess.get('user')))
st, tok = call(api + '/auth/token', headers=H); print('token', st)
A = dict(H, Authorization='Bearer ' + tok['token'])
fx = json.load(open(os.path.join(os.path.dirname(__file__), '../ios/fixtures/ios-session.json')))['session']
row = {'passage_id': fx['passage']['id'], 'passage_title': fx['passage']['title'], 'word_count': len(fx['layout']['words']),
       'wpm': 225.8, 'fixations_per_100': 90.0, 'regression_rate': 12.0, 'avg_fixation_ms': 230.0, 'accuracy_deg': 1.2,
       'source': 'truedepth', 'payload': fx}
st, ins = call(api + '/rest/reading_sessions?select=id', 'POST', row, dict(A, Prefer='return=representation')); print('insert truedepth', st, ins)
st, bad = call(api + '/rest/reading_sessions?select=id', 'POST', dict(row, source='bogus'), dict(A, Prefer='return=representation')); print('insert bogus source (expect 4xx)', st)
st, rows = call(api + '/rest/reading_sessions?select=id,passage_title,wpm,regression_rate,fixations_per_100,created_at,source&order=created_at.desc&limit=50', headers=A); print('list', st, [(r['id'], r['source']) for r in rows])
rid = ins[0]['id']
st, got = call(api + f'/rest/reading_sessions?select=id,payload&id=eq.{rid}', headers=A); print('get', st, got[0]['payload']['ios']['frameRate'] if st == 200 else got)
st, anon = call(api + '/rest/reading_sessions?select=id', headers=H); print('anon list (expect [] or 4xx)', st, anon)
st, _ = call(api + f'/rest/reading_sessions?id=eq.{rid}', 'DELETE', None, A); print('delete', st)
st, _ = call(api + '/auth/sign-out', 'POST', {}, H); print('sign-out', st)
