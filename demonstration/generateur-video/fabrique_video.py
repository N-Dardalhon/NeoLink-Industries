# Fabrique la vidéo de démonstration de la maquette NeoLink (sans pfSense ni Zabbix).
# Images 1920x1080 générées avec Pillow, encodage VP8/WebM avec GStreamer.
import json, math, os, sys, subprocess, shutil
from multiprocessing import Pool
from PIL import Image, ImageDraw, ImageFont, ImageFilter

W, H, FPS = 1920, 1080, 25
ICI = os.path.dirname(os.path.abspath(__file__))
SORTIE = os.path.join(ICI, 'images')
MARINE, MARINE2, ORANGE, BLANC = (14, 42, 71), (22, 58, 96), (232, 119, 46), (255, 255, 255)
GRIS, CLAIR, VERT, ROUGE, JAUNE = (120, 135, 150), (238, 242, 247), (46, 160, 90), (210, 60, 60), (250, 214, 90)
F = '/usr/share/fonts/truetype/'
def police(n, t): return ImageFont.truetype(F + n, t)
TITRE = lambda t: police('ubuntu/Ubuntu-B.ttf', t)
TEXTE = lambda t: police('dejavu/DejaVuSans.ttf', t)
GRAS = lambda t: police('dejavu/DejaVuSans-Bold.ttf', t)
MONO = lambda t: police('dejavu/DejaVuSansMono.ttf', t)
MONOG = lambda t: police('dejavu/DejaVuSansMono-Bold.ttf', t)

SCENES = json.load(open(os.path.join(ICI, 'scenes.json'), encoding='utf-8'))
for _s in SCENES:
    if _s['type'] == 'terminal':
        _lmax = max(len(l) + (6 if l.startswith('$ ') else -3 if l[:1] == '!' else 0) for l in _s['lignes'])
        _s.setdefault('taille', min(28 if len(_s['lignes']) <= 15 else 25, int(1690 / (0.602 * _lmax))))
        _tt = 0.35 + sum(len(l[2:]) / 38.0 + 0.35 if l.startswith('$ ') else 0.07 for l in _s['lignes'])
        _s['duree'] = round(max(_s['duree'], _tt + 3.5), 1)
CHAPITRES = [s['chapitre'] for s in SCENES if s['type'] == 'chapitre']

def ease(x): x = max(0, min(1, x)); return 1 - (1 - x) ** 3

# ---------- habillage commun ----------
def habillage(im, sc, t, total_t, debut):
    d = ImageDraw.Draw(im)
    if sc['type'] not in ('intro', 'fin'):
        d.rectangle([0, 0, W, 64], fill=MARINE)
        d.text((40, 17), 'NeoLink Industries', font=TITRE(28), fill=BLANC)
        d.text((320, 22), '·  démonstration de la maquette du SI', font=TEXTE(20), fill=(170, 190, 210))
        if sc.get('chapitre'):
            txt = sc['chapitre']; w = d.textlength(txt, font=GRAS(22))
            d.rounded_rectangle([W - w - 80, 14, W - 30, 50], 18, fill=ORANGE)
            d.text((W - w - 55, 18), txt, font=GRAS(22), fill=BLANC)
    # sous-titre
    st = sc.get('sous_titre')
    if st and t > 0.3:
        a = int(235 * ease((t - 0.3) / 0.4))
        f = TEXTE(30); lignes = couper(st, f, 1500)
        hh = 46 * len(lignes) + 26; y0 = H - 40 - hh - 18
        calque = Image.new('RGBA', (W, H), (0, 0, 0, 0)); c = ImageDraw.Draw(calque)
        wmax = max(c.textlength(l, font=f) for l in lignes)
        c.rounded_rectangle([W / 2 - wmax / 2 - 30, y0, W / 2 + wmax / 2 + 30, y0 + hh], 16, fill=(10, 20, 35, int(a * 0.88)))
        for i, l in enumerate(lignes):
            c.text((W / 2 - c.textlength(l, font=f) / 2, y0 + 13 + 46 * i), l, font=f, fill=(255, 255, 255, a))
        im.paste(Image.alpha_composite(im.convert('RGBA'), calque).convert('RGB'))
        d = ImageDraw.Draw(im)
    # barre de progression + numéro
    p = (debut + t) / total_t
    d.rectangle([0, H - 12, W, H], fill=(30, 45, 65))
    d.rectangle([0, H - 12, int(W * p), H], fill=ORANGE)
    n = len(CHAPITRES)
    for i in range(1, n + 1):
        x = int(W * i / (n + 1)); d.rectangle([x - 1, H - 12, x + 1, H], fill=(14, 42, 71))
    num = f"{SCENES.index(sc) + 1} / {len(SCENES)}"
    d.text((W - 30 - d.textlength(num, font=TEXTE(18)), H - 38), num, font=TEXTE(18), fill=GRIS if sc['type'] not in ('intro', 'fin', 'chapitre') else (170, 190, 210))

def couper(txt, f, larg):
    mots, lignes, cur = txt.split(), [], ''
    d = ImageDraw.Draw(Image.new('RGB', (1, 1)))
    for m in mots:
        essai = (cur + ' ' + m).strip()
        if d.textlength(essai, font=f) > larg and cur: lignes.append(cur); cur = m
        else: cur = essai
    return lignes + [cur] if cur else lignes

def fond_clair():
    im = Image.new('RGB', (W, H), CLAIR); return im

def fond_marine():
    im = Image.new('RGB', (W, H), MARINE); d = ImageDraw.Draw(im)
    for i in range(0, H, 4):
        k = i / H; d.line([(0, i), (W, i)], fill=(int(14 + 10 * k), int(42 + 14 * k), int(71 + 22 * k)), width=4)
    return im

# ---------- types de scènes ----------
def s_intro(sc, t):
    im = fond_marine(); d = ImageDraw.Draw(im)
    # réseau décoratif
    import random; r = random.Random(7); pts = [(r.randint(0, W), r.randint(0, H)) for _ in range(40)]
    for i, a in enumerate(pts):
        for b in pts[i + 1:]:
            if math.dist(a, b) < 260: d.line([a, b], fill=(40, 75, 110), width=1)
    for (x, y) in pts: d.ellipse([x - 4, y - 4, x + 4, y + 4], fill=(60, 100, 140))
    k = ease(t / 1.0)
    d.rectangle([160, 330, 160 + int(140 * k), 338], fill=ORANGE)
    a = int(255 * ease(t / 0.8))
    d.text((160, 370), sc['titre'], font=TITRE(96), fill=(255, 255, 255))
    d.text((160, 490), sc['sous'], font=TEXTE(40), fill=(200, 215, 230))
    if t > 0.8:
        for i, l in enumerate(sc.get('lignes', [])):
            d.text((160, 610 + 50 * i), l, font=TEXTE(28) if i else GRAS(28), fill=(170, 190, 210) if i else ORANGE)
    return im

def s_chapitre(sc, t):
    im = fond_marine(); d = ImageDraw.Draw(im)
    k = ease(t / 0.7)
    num = sc['numero']
    d.text((160 - int(60 * (1 - k)), 300), num, font=TITRE(220), fill=ORANGE)
    d.text((520, 360), sc['titre'], font=TITRE(84), fill=BLANC)
    d.rectangle([520, 470, 520 + int(260 * k), 476], fill=ORANGE)
    for i, l in enumerate(couper(sc.get('texte', ''), TEXTE(34), 1250)):
        d.text((520, 505 + 48 * i), l, font=TEXTE(34), fill=(190, 205, 222))
    return im

def s_terminal(sc, t):
    im = fond_clair(); d = ImageDraw.Draw(im)
    x0, y0, x1, y1 = 90, 110, W - 90, H - 175
    ombre = Image.new('RGBA', (W, H), (0, 0, 0, 0)); ImageDraw.Draw(ombre).rounded_rectangle([x0 + 8, y0 + 12, x1 + 8, y1 + 12], 14, fill=(0, 0, 0, 70))
    im.paste(Image.alpha_composite(im.convert('RGBA'), ombre.filter(ImageFilter.GaussianBlur(12))).convert('RGB')); d = ImageDraw.Draw(im)
    linux = sc.get('linux')
    fondt = (30, 30, 36) if linux else (1, 36, 86)
    d.rounded_rectangle([x0, y0, x1, y1], 14, fill=fondt)
    d.rounded_rectangle([x0, y0, x1, y0 + 50], 14, fill=(228, 228, 230)); d.rectangle([x0, y0 + 30, x1, y0 + 50], fill=(228, 228, 230))
    d.text((x0 + 22, y0 + 12), sc['fenetre'], font=MONOG(22), fill=(40, 40, 40))
    for i, c in enumerate([(240, 90, 80), (245, 190, 70), (95, 200, 90)]):
        cx = x1 - 30 - 34 * (2 - i); d.ellipse([cx - 10, y0 + 15, cx + 10, y0 + 35], fill=c)
    f, fg = MONO(sc.get('taille', 25)), MONOG(sc.get('taille', 25)); lh = int(sc.get('taille', 25) * 1.45)
    invite = sc.get('invite', 'PS C:\\> ')
    # chronologie : commande tapée à 38 car/s, sorties à 0,07 s par ligne
    vis, tt = [], 0.35
    for l in sc['lignes']:
        if l.startswith('$ '):
            cmd = l[2:]; n = len(cmd) / 38.0
            if t < tt: break
            vis.append(('cmd', cmd[:int((t - tt) * 38) + 1] if t < tt + n else cmd, t < tt + n))
            tt += n + 0.35
            if t < tt - 0.35: break
        else:
            if t < tt: break
            vis.append(('out', l, False)); tt += 0.07
    maxl = (y1 - y0 - 80) // lh
    vis = vis[-maxl:]
    y = y0 + 68
    for typ, txt, encours in vis:
        if typ == 'cmd':
            d.text((x0 + 26, y), invite, font=fg, fill=JAUNE if not linux else (120, 220, 120))
            xi = x0 + 26 + d.textlength(invite, font=fg)
            d.text((xi, y), txt, font=fg, fill=(255, 236, 150) if not linux else BLANC)
            if encours and int(t * 3) % 2 == 0:
                xc = xi + d.textlength(txt, font=fg); d.rectangle([xc + 2, y + 3, xc + 14, y + lh - 6], fill=BLANC)
        else:
            col = (230, 235, 240)
            for pre, c in (('!v ', (110, 225, 140)), ('!r ', (255, 120, 110)), ('!o ', (255, 170, 100)), ('!g ', (150, 165, 185)), ('!b ', (140, 200, 255))):
                if txt.startswith(pre): txt, col = txt[3:], c
            d.text((x0 + 26, y), txt, font=f, fill=col)
        y += lh
    return im

def s_image(sc, t):
    im = Image.new('RGB', (W, H), BLANC); d = ImageDraw.Draw(im)
    if sc.get('titre'):
        d.text((90, 92), sc['titre'], font=TITRE(46), fill=MARINE)
    src = Image.open(sc['fichier']).convert('RGB')
    zone_w, zone_h, top = W - 180, H - 175 - 170, 160
    r = min(zone_w / src.width, zone_h / src.height)
    z = 1 + 0.04 * (t / sc['duree'])
    w, h = int(src.width * r * z), int(src.height * r * z)
    im.paste(src.resize((w, h), Image.LANCZOS), ((W - w) // 2, top + (zone_h - h) // 2))
    return im

def s_cartes(sc, t):
    im = fond_clair(); d = ImageDraw.Draw(im)
    d.text((90, 92), sc['titre'], font=TITRE(50), fill=MARINE)
    cartes = sc['cartes']; col = sc.get('colonnes', 2)
    rangs = math.ceil(len(cartes) / col)
    gw, gh, top = (W - 180 - 30 * (col - 1)) / col, min(165, (H - 380 - 24 * (rangs - 1)) / rangs), 185
    for i, c in enumerate(cartes):
        k = ease((t - 0.4 - 0.35 * i) / 0.45)
        if k <= 0: continue
        cx, cy = 90 + (i % col) * (gw + 30), top + (i // col) * (gh + 24) + int(30 * (1 - k))
        coul = {'v': VERT, 'o': ORANGE, 'r': ROUGE}.get(c.get('c', 'v'), MARINE)
        d.rounded_rectangle([cx, cy, cx + gw, cy + gh], 16, fill=BLANC, outline=(210, 218, 228), width=2)
        d.rounded_rectangle([cx, cy, cx + 12, cy + gh], 6, fill=coul)
        ic = c.get('i', '✔'); d.ellipse([cx + 34, cy + gh / 2 - 30, cx + 94, cy + gh / 2 + 30], fill=coul)
        d.text((cx + 64 - d.textlength(ic, font=GRAS(30)) / 2, cy + gh / 2 - 19), ic, font=GRAS(30), fill=BLANC)
        d.text((cx + 120, cy + gh / 2 - (40 if c.get('d') else 18)), c['t'], font=GRAS(32), fill=MARINE)
        if c.get('d'):
            for j, l in enumerate(couper(c['d'], TEXTE(24), gw - 150)[:2]):
                d.text((cx + 120, cy + gh / 2 + 4 + 30 * j), l, font=TEXTE(24), fill=(80, 95, 110))
    return im

def boite(d, x, y, w, h, titre, lignes, coul, k=1):
    d.rounded_rectangle([x, y, x + w, y + h], 18, fill=BLANC, outline=coul, width=4)
    d.rounded_rectangle([x, y, x + w, y + 58], 18, fill=coul); d.rectangle([x, y + 40, x + w, y + 58], fill=coul)
    d.text((x + 22, y + 12), titre, font=GRAS(30), fill=BLANC)
    for i, l in enumerate(lignes):
        d.text((x + 22, y + 76 + 36 * i), l, font=TEXTE(25) if i else GRAS(25), fill=(50, 60, 75))

def fleche(d, a, b, coul, txt='', k=1):
    (x0, y0), (x1, y1) = a, b
    xe, ye = x0 + (x1 - x0) * k, y0 + (y1 - y0) * k
    d.line([(x0, y0), (xe, ye)], fill=coul, width=6)
    if k >= 1:
        ang = math.atan2(y1 - y0, x1 - x0)
        d.polygon([(x1, y1), (x1 - 22 * math.cos(ang - .45), y1 - 22 * math.sin(ang - .45)), (x1 - 22 * math.cos(ang + .45), y1 - 22 * math.sin(ang + .45))], fill=coul)
        if txt:
            for i, l in enumerate(txt.split('\n')):
                w = d.textlength(l, font=GRAS(23)); d.text(((x0 + x1) / 2 - w / 2, (y0 + y1) / 2 - 40 + 28 * i - (28 if '\n' in txt else 0)), l, font=GRAS(23), fill=coul)

def s_archi(sc, t):
    im = fond_clair(); d = ImageDraw.Draw(im)
    d.text((90, 92), "Les machines virtuelles de la maquette", font=TITRE(50), fill=MARINE)
    d.text((90, 152), "Hyperviseur KVM sur le PC de Nathan · domaine neolink.intra", font=TEXTE(28), fill=GRIS)
    # zones
    d.rounded_rectangle([90, 230, 1350, 860], 24, outline=(70, 120, 190), width=4, fill=(232, 240, 250))
    d.text((120, 245), "LAN du siège · 192.168.174.0/24", font=GRAS(28), fill=(50, 95, 165))
    d.rounded_rectangle([1400, 230, 1830, 520], 24, outline=ROUGE, width=4, fill=(252, 236, 236))
    d.text((1430, 245), "DMZ · 172.16.0.0/24", font=GRAS(28), fill=ROUGE)
    vms = [((130, 310), 'SRVDC1', ['Win. Server 2022 · .11', 'Annuaire AD, DNS, DHCP', 'Fichiers DFS, AD CS (PKI)', 'Sauvegardes vers le NAS'], MARINE),
           ((560, 310), 'SRV-SUP', ['Ubuntu 24.04 · .25', 'Docker', 'Intranet en HTTPS', '(certificat NeoLink-CA)'], (60, 110, 170)),
           ((990, 310), 'PC01', ['Windows 11 · .20', 'Poste d’un salarié', 'joint au domaine', 'GPO appliquées'], (90, 130, 180)),
           ((1430, 310), 'WEB01', ['Alpine Linux · .10', 'Site vitrine public'], ROUGE)]
    for i, ((x, y), n, l, c) in enumerate(vms):
        k = ease((t - 0.3 - 0.4 * i) / 0.5)
        if k > 0: boite(d, x, y + int(20 * (1 - k)), 380 if n != 'WEB01' else 370, 200 if n == 'WEB01' else 230, n, l, c)
    k = ease((t - 2.0) / 0.6)
    if k > 0:
        d.rounded_rectangle([560, 640, 1310, 830], 18, fill=(60, 70, 85))
        d.text((590, 660), "Pare-feu fw01 · passerelle .254", font=GRAS(30), fill=BLANC)
        d.text((590, 710), "4 zones : WAN, LAN, DMZ, VISITEURS", font=TEXTE(26), fill=(220, 225, 232))
        d.text((590, 750), "Point d’entrée du VPN des nomades", font=TEXTE(26), fill=(220, 225, 232))
        d.rounded_rectangle([130, 640, 510, 830], 18, fill=BLANC, outline=VERT, width=4)
        d.text((155, 660), "Disque NAS (S:)", font=GRAS(30), fill=VERT)
        d.text((155, 710), "40 Go · sauvegardes", font=TEXTE(26), fill=(60, 70, 85))
        d.text((155, 750), "Windows Server Backup", font=TEXTE(26), fill=(60, 70, 85))
    k = ease((t - 2.8) / 0.6)
    if k > 0:
        d.rounded_rectangle([1400, 600, 1830, 860], 24, outline=ORANGE, width=4, fill=(255, 244, 232))
        d.text((1430, 615), "Internet / nomades", font=GRAS(28), fill=ORANGE)
        d.text((1430, 670), "Salarié en déplacement", font=TEXTE(26), fill=(60, 70, 85))
        d.text((1430, 710), "VPN · réseau 10.30.0.0/24", font=TEXTE(26), fill=(60, 70, 85))
        fleche(d, (1400, 740), (1315, 740), ORANGE, '', k)
    return im

def s_vpn(sc, t):
    im = fond_clair(); d = ImageDraw.Draw(im)
    d.text((90, 92), "Le parcours d’une connexion VPN", font=TITRE(50), fill=MARINE)
    etapes = [((90, 330), 'Salarié nomade', ['claire.martin', 'Client OpenVPN', 'Vérifie le certificat', 'du serveur (NeoLink-CA)'], ORANGE),
              ((740, 330), 'Pare-feu fw01', ['Serveur OpenVPN', 'UDP 1194 sur le WAN', 'Certificat fw01', 'signé par NeoLink-CA'], (60, 70, 85)),
              ((1390, 330), 'SRVDC1', ['Annuaire AD', 'LDAPS (port 636)', 'Membre de GG_VPN ?', 'oui → accès au LAN'], MARINE)]
    for i, ((x, y), n, l, c) in enumerate(etapes):
        k = ease((t - 0.3 - 1.1 * i) / 0.5)
        if k > 0: boite(d, x, y, 440, 250, n, l, c)
        if i and k > 0:
            fleche(d, (x - 195, y + 150), (x - 12, y + 150), c if i == 2 else ORANGE, '', k)
            for j, lg in enumerate(['', 'tunnel TLS 1.3|AES-256-GCM', 'identifiant|vérifié en LDAPS'][i].split('|')):
                wl = d.textlength(lg, font=GRAS(23)); d.text((x - 103 - wl / 2, y + 70 + 30 * j), lg, font=GRAS(23), fill=c if i == 2 else ORANGE)
    k = ease((t - 3.8) / 0.6)
    if k > 0:
        for i, (ok, txt) in enumerate([(True, "claire.martin (groupe GG_VPN) → connectée, adresse 10.30.0.2"), (False, "julie.petit (hors du groupe) → refusée"), (True, "Seul port ouvert sur Internet : UDP 1194 · trafic VPN filtré et journalisé")]):
            if t < 3.8 + 0.5 * i: continue
            y = 660 + 64 * i; c = VERT if ok else ROUGE
            d.ellipse([110, y, 150, y + 40], fill=c); d.text((118 if ok else 121, y + 3), '✔' if ok else '✖', font=GRAS(26), fill=BLANC)
            d.text((175, y + 3), txt, font=TEXTE(30), fill=(40, 50, 65))
    return im

def s_fin(sc, t):
    im = s_intro(sc, t); return im

TYPES = dict(intro=s_intro, chapitre=s_chapitre, terminal=s_terminal, image=s_image, cartes=s_cartes, archi=s_archi, vpn=s_vpn, fin=s_fin)

def plan():
    debut, jobs, n = 0.0, [], 0
    total = sum(s['duree'] for s in SCENES)
    for i, sc in enumerate(SCENES):
        nf = int(sc['duree'] * FPS)
        for k in range(nf): jobs.append((i, k / FPS, total, debut, n)); n += 1
        debut += sc['duree']
    return jobs, total

def rendu(job):
    i, t, total, debut, n = job
    sc = SCENES[i]; im = TYPES[sc['type']](sc, t); habillage(im, sc, t, total, debut)
    # fondu d'entrée depuis la scène précédente
    if i and t < 0.4:
        p = SCENES[i - 1]; ip = TYPES[p['type']](p, p['duree'] - 1 / FPS); habillage(ip, p, p['duree'] - 1 / FPS, total, debut - 1 / FPS)
        im = Image.blend(ip, im, ease(t / 0.4))
    im.save(os.path.join(SORTIE, f'f{n:05d}.jpg'), quality=90)

if __name__ == '__main__':
    shutil.rmtree(SORTIE, ignore_errors=True); os.makedirs(SORTIE)
    jobs, total = plan()
    if len(sys.argv) > 1 and sys.argv[1] == 'apercu':
        for i, sc in enumerate(SCENES):
            j = [x for x in jobs if x[0] == i][int(sc['duree'] * FPS * 0.8)]
            rendu(j); os.rename(os.path.join(SORTIE, f'f{j[4]:05d}.jpg'), os.path.join(SORTIE, f'apercu-{i:02d}.jpg'))
        sys.exit()
    print(f'{len(jobs)} images, {total:.0f} s'); sys.stdout.flush()
    with Pool(int(sys.argv[2]) if len(sys.argv) > 2 else 6) as p:
        for k, _ in enumerate(p.imap_unordered(rendu, jobs, chunksize=25)):
            if k % 500 == 0: print(k); sys.stdout.flush()
