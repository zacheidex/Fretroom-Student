"""Small CDP client for a locally forwarded test WebView (requires websocket-client)."""
import json, time, urllib.request, websocket
class Chrome:
 def __init__(self):
  pages=json.load(urllib.request.urlopen("http://127.0.0.1:9224/json"))
  page=next(p for p in pages if p.get("type")=="page" and "android_asset" in p.get("url",""))
  self.socket=websocket.create_connection(page["webSocketDebuggerUrl"],suppress_origin=True,timeout=30)
  self.seq=0
 def call(self,method,params=None):
  self.seq+=1; seq=self.seq
  self.socket.send(json.dumps({"id":seq,"method":method,"params":params or {}}))
  while True:
   message=json.loads(self.socket.recv())
   if message.get("id")==seq:
    if "error" in message:raise RuntimeError(message["error"])
    return message.get("result",{})
 def js(self,expression):
  r=self.call("Runtime.evaluate",{"expression":expression,"returnByValue":True,"awaitPromise":True,"userGesture":True})
  if "exceptionDetails" in r:raise RuntimeError(r["exceptionDetails"])
  return r.get("result",{}).get("value")
 def until(self,expression,seconds=90):
  end=time.monotonic()+seconds
  while time.monotonic()<end:
   if self.js(expression):return
   time.sleep(.3)
  raise TimeoutError(expression)
