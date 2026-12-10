import os, itertools, html
import sys
ROOT=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','src')
ref=itertools.count()
def esc(s): return html.escape(s, quote=False)
def item(cls, name, props_xml='', children='', source=None):
    r=f'RBX{next(ref):08X}'
    src = f'<ProtectedString name="Source"><![CDATA[{source}]]></ProtectedString>' if source is not None else ''
    return f'<Item class="{cls}" referent="{r}"><Properties><string name="Name">{esc(name)}</string>{props_xml}{src}</Properties>{children}</Item>\n'
def read(p): return open(os.path.join(ROOT,p),encoding='utf-8').read()
def modules(folder):
    out=''
    for f in sorted(os.listdir(os.path.join(ROOT,folder))):
        if f.endswith('.lua') and not f.startswith('init.'):
            out+=item('ModuleScript', f[:-4], source=read(os.path.join(folder,f)))
    return out
shared=item('Folder','SkiShared',children=modules('ReplicatedStorage/SkiShared'))
server=item('Script','SkiServer',source=read('ServerScriptService/SkiServer/init.server.lua'),children=modules('ServerScriptService/SkiServer'))
client=item('LocalScript','SkiClient',source=read('StarterPlayer/StarterPlayerScripts/SkiClient/init.client.lua'),children=modules('StarterPlayer/StarterPlayerScripts/SkiClient'))
doc=('<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
     'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">\n'
     + item('Workspace','Workspace','<bool name="StreamingEnabled">false</bool>')
     + item('Lighting','Lighting','<token name="Technology">4</token>')
     + item('ReplicatedStorage','ReplicatedStorage',children=shared)
     + item('ServerScriptService','ServerScriptService',children=server)
     + item('StarterPlayer','StarterPlayer',children=item('StarterPlayerScripts','StarterPlayerScripts',children=client))
     + '</roblox>\n')
out=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','build','SkokiNarciarskie.rbxlx')
open(out,'w',encoding='utf-8').write(doc)
print(out, len(doc))
