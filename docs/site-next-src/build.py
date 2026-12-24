"""Writes index.html, features.html and tutorials.html. Words are in content.py and home.py, looks in css/manual.css."""
import json,os,re,html,sys
H=os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0,H)
from content import *
OUT=(sys.argv[1] if len(sys.argv)>1 else os.path.join(H,'..','site-next')).rstrip('/')+'/'
FAM=json.load(open(os.path.join(H,'families.json')))
SITE='https://beatrealms3d.pages.dev/'
amp=lambda t:re.sub(r'&(?!\w+;|#)','&amp;',t)
CROWN='<svg viewBox="0 0 16 12" aria-hidden="true"><path d="M0 2l4 3.6L8 0l4 5.6L16 2l-1.6 10H1.6z"/></svg>'
PRO=f'<span class="pro">{CROWN}Pro</span>'
def head(title,desc,url,og,extra=''):
    return f'''<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>{title}</title>
<meta name="description" content="{desc}">
<link rel="canonical" href="{SITE}{url}">
<meta property="og:title" content="{title}">
<meta property="og:description" content="{og}">
<meta property="og:type" content="website">
<meta property="og:url" content="{SITE}{url}">
<meta property="og:image" content="{SITE}assets/og-image.png">
<meta name="twitter:card" content="summary_large_image">
<meta name="theme-color" content="#ffc61a">
<link rel="icon" type="image/png" href="./assets/icon.png">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Barlow+Semi+Condensed:wght@500;600&amp;family=Barlow:wght@400;500;600&amp;family=Sansita:wght@800&amp;display=swap">
<link rel="stylesheet" href="./css/manual.css">
{extra}<noscript><style>@media (max-width:999px) and (min-height:560px){{.page.sleeve .tag{{min-height:12rem!important}}}}.pages{{overflow:auto}}.sheet{{overflow:auto}}.turn,.needle,.key:not(a),.playhere,.director .switch,.data input,.data output{{display:none!important}}[hidden]{{display:block!important}}.ask .qs{{overflow:auto}}.qa .a{{position:static;width:auto;font-size:max(15px,1.8rem);padding-bottom:1.4rem;max-width:80rem}}.ask .foot{{display:none}}</style></noscript>
</head>
'''
def top(here,sound=False):
    a=lambda f,n:f'<a href="./{f}"{" aria-current=\"page\"" if f==here else ""}>{n}</a>'
    key='<button class="key" type="button" data-sound aria-pressed="false"><i aria-hidden="true"></i><span>Play the song</span></button>' if sound else '<a class="key" href="./index.html"><span style="position:static;width:auto;height:auto;clip-path:none">Home</span></a>' if 0 else ''
    return f'''<body>
<a class="skip" href="#pages">Skip to content</a>
<header class="top"><a class="logo" href="{"#start" if here=="index.html" else "./index.html"}" aria-label="BeatRealms 3D home"></a><nav aria-label="Site">{"" if here=="index.html" else a("index.html","Home")}{a("features.html","Features")}{a("tutorials.html","Guides")}</nav>{key}</header>
<main class="pages" id="pages">
'''
ARR=lambda d:f'<svg viewBox="0 0 16 16" aria-hidden="true"><path d="M{"11 2L5 8l6 6" if d<0 else "5 2l6 6-6 6"}" fill="none" stroke="currentColor" stroke-width="2.4"/></svg>'
def tail(names,label,scripts):
    li=''.join(f'<li><a href="#{i}">{n}</a></li>' for i,n in names)
    return f'''
</main>
<nav class="dial" style="--n:{len(names)}" aria-label="{label}"><span class="needle"></span><ol>{li}</ol><button class="turn prev" type="button" aria-label="Previous page">{ARR(-1)}</button><button class="turn next" type="button" aria-label="Next page">{ARR(1)}</button></nav>
{scripts}
</body>
</html>
'''
def scr(n): return f'./assets/screens/{n}.webp'
def img(n,alt='',lazy=True): return f'<img src="{scr(n)}" width="419" height="920" alt="{html.escape(alt)}"{" loading=\"lazy\"" if lazy else ""}>'
def cut(n,y,h,alt='',cls='',lazy=True):
    return f'<div class="cut {cls}" style="--h:{h};--p:{y/(920-h)*100:.2f}%">{img(n,alt,lazy)}</div>'
def phone(n,alt,lazy=True,cls='at'): return f'<div class="phone {cls}">{img(n,alt,lazy)}</div>'
def page(i,cls,body,before=''):
    return f'\n<section class="page {cls}" id="{i}" aria-labelledby="{i}-h" tabindex="-1">{before}<div class="sheet">\n{body}\n</div></section>\n'
def part(side,p,inn,name,text,y,h,src,up=0):
    st=f'--p:{p};--in:{inn/10:g}rem'+(f';--up:{up/10:g}rem' if up else '')
    return f'<div class="part {side}{" up" if up else ""}" style="{st}">{cut(src,y,h)}<h3><span>{name}</span><i class="line"><i></i></i></h3><p>{text}</p></div>'
def qa(items,g):
    o=''
    for k,(q,a) in enumerate(items):
        o+=f'<div class="qa"><button type="button" aria-expanded="{"true" if k==0 else "false"}" aria-controls="{g}{k}">{amp(q)}</button><div class="a" data-q="{html.escape(q)}" id="{g}{k}"{"" if k==0 else " hidden"}><p>{amp(a)}</p></div></div>'
    return f'<div class="qs">{o}</div>'.replace('<p></p>','')
FOOT='<p class="foot at"><a href="./index.html">Home</a><a href="./features.html">Features</a><a href="./tutorials.html">Guides</a><a href="./privacy-policy.html">Privacy policy</a><a href="./delete-account.html">Delete my data</a><a href="mailto:tt.i.bogers@gmail.com">Contact</a></p>'
PLAYJS='<script type="module" src="./js/pages.js"></script>'
def live(shape='',still='neon_city',cls='',extra=''): return f'<canvas class="live {cls}" data-live{f" data-shape={chr(34)}{shape}{chr(34)}" if shape else ""}{extra} style="background-image:url(./assets/{still}.webp)" aria-hidden="true"></canvas>'

exec(open(os.path.join(H,'home.py')).read())
exec(open(os.path.join(H,'features.py')).read())
exec(open(os.path.join(H,'guides.py')).read())
