"""Draws the logo and the app icon. Run: python3 make_art.py

Needs rsvg-convert, which can draw shadows."""
import io
import os
import subprocess
from PIL import Image

ART = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(ART, '..', 'mobile')
APP = os.path.join(ROOT, 'apps/database')
ASSETS = os.path.join(APP, 'assets')
RES = os.path.join(APP, 'android/app/src/main/res')

def g(body, transform='', extra=''):
    return f'<g transform="{transform}" {extra}>{body}</g>'


def svg(w, h, body, view=None):
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="{view or f"0 0 {w} {h}"}">{body}</svg>'


def save(image, *path):
    path = os.path.join(*path)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    image.save(path)


# The logo: sheets of paper, fanned out, with a lock on the one in front. The same shapes are in
# logo_drawing.dart, for the opening animation.

SIZE = 1024
GROUND = '#0074FF'  # The one colour nearest to it. Also in colors.xml, pubspec.yaml and logo_drawing.dart


def number(v):
    return f'{v:.2f}'.rstrip('0').rstrip('.')


def path(*parts):
    return ' '.join(part if isinstance(part, str) else number(part) for part in parts)


def round_box(x, y, w, h, r):
    """With corners that start more softly than a circle does."""
    k = r * .36
    return path('M', x + r, y, 'H', x + w - r, 'C', x + w - k, y, x + w, y + k, x + w, y + r, 'V', y + h - r,
                'C', x + w, y + h - k, x + w - k, y + h, x + w - r, y + h, 'H', x + r,
                'C', x + k, y + h, x, y + h - k, x, y + h - r, 'V', y + r, 'C', x, y + k, x + k, y, x + r, y, 'Z')


# The sheets from the front to the back: where their middle is, how far they are turned, and how solid
# they are.
SHEETS = [(456, 540, -8, 1), (522, 502, 2, .78), (582, 474, 12, .5)]
GAP = 10
# How much larger they are on the icon, of which they fill almost four fifths. With more,
# phones with round icons would cut the corners off. Also in logo_drawing.dart.
ZOOM = 1.3
MIDDLE = (521, 506)  # Of the sheets together, as the eye sees it


def sheet_shape(more=0):
    w, h, r = 444 + 2 * more, 520 + 2 * more, 130 + more
    return round_box(-w / 2, -h / 2, w, h, r)


def lock(x=0, y=0, k=1):
    """Its body, and the shackle with the hole in it, for the even-odd rule. The middle of it all is at x, y."""
    w, h, corner = 252 * k, 190 * k, 40 * k
    rise, out, thick = 114 * k, 86 * k, 44 * k
    top, left, right = y - (h + rise) / 2 + rise, x - w / 2, x + w / 2
    end, bow, inner, c = top + h, top - rise + out, out - thick, corner * .36
    return path('M', left + corner, top, 'H', x - out, 'V', bow, 'A', out, out, 0, 0, 1, x + out, bow, 'V', top,
                'H', right - corner, 'C', right - c, top, right, top + c, right, top + corner, 'V', end - corner,
                'C', right, end - c, right - c, end, right - corner, end, 'H', left + corner,
                'C', left + c, end, left, end - c, left, end - corner, 'V', top + corner,
                'C', left, top + c, left + c, top, left + corner, top, 'Z',
                'M', x - inner, top, 'V', bow, 'A', inner, inner, 0, 0, 1, x + inner, bow, 'V', top, 'Z')


PAPER_LIGHT = ('<linearGradient id="paper" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#FFFFFF"/>'
               '<stop offset="1" stop-color="#E9F2FF"/></linearGradient>')
SKY_LIGHT = ('<linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#3AA8FF"/>'
             '<stop offset=".45" stop-color="#0A84FF"/><stop offset="1" stop-color="#0057F0"/></linearGradient>')


def lifted(shape, hole, blur=26, drop=26, shade='#002A8C', dark=.32, place=''):
    """A white shape with a hole in it, floating over what is behind."""
    return (f'<defs>{PAPER_LIGHT}<filter id="soft" x="-40%" y="-40%" width="180%" height="190%">'
            f'<feGaussianBlur stdDeviation="{blur}"/></filter></defs>'
            f'<path d="{shape}" fill="{shade}" fill-opacity="{dark}" filter="url(#soft)" transform="translate(0 {drop}) {place}"/>'
            f'<path fill-rule="evenodd" fill="url(#paper)" d="{shape} {hole}" transform="{place}"/>')


def stack(front):
    """The sheets behind the front one, with a gap around those that are before them, and then the front."""
    turned = [f'translate({x} {y}) rotate({turn})' for x, y, turn, _ in SHEETS]
    all_ = f'x="{-SIZE}" y="{-SIZE}" width="{3 * SIZE}" height="{3 * SIZE}"'
    body = ('<defs><linearGradient id="glass" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#fff"/>'
            '<stop offset="1" stop-color="#fff" stop-opacity=".55"/></linearGradient></defs>')
    for i in (2, 1):
        before = ''.join(f'<path d="{sheet_shape(GAP)}" transform="{turned[j]}"/>' for j in range(i))
        body += (f'<mask id="before{i}" maskUnits="userSpaceOnUse" {all_}><rect {all_} fill="#fff"/>{before}</mask>'
                 f'<g mask="url(#before{i})"><path d="{sheet_shape()}" transform="{turned[i]}" fill="url(#glass)" '
                 f'fill-opacity="{SHEETS[i][3]}"/></g>')
    return body + front(turned[0])


def render(source, width, height=None):
    """Like png, but with shadows."""
    command = ['rsvg-convert', '-w', str(width), '-h', str(height or width)]
    data = subprocess.run(command, input=source.encode(), stdout=subprocess.PIPE, check=True).stdout
    return Image.open(io.BytesIO(data)).convert('RGBA')


def zoomed(body):
    return g(body, f'translate({SIZE / 2} {SIZE / 2}) scale({ZOOM}) translate({-MIDDLE[0]} {-MIDDLE[1]})')


mark = zoomed(stack(lambda place: lifted(sheet_shape(), lock(), place=place)))
ground_ = lambda rx=0, gap=0: (f'<defs>{SKY_LIGHT}</defs><rect x="{gap}" y="{gap}" width="{SIZE - 2 * gap}" '
                               f'height="{SIZE - 2 * gap}" rx="{rx}" fill="url(#sky)"/>')
logo = svg(SIZE, SIZE, ground_() + mark)
open(os.path.join(ART, 'logo.svg'), 'w').write(logo + '\n')
save(render(logo, 1024), ART, 'logo.png')
save(render(logo, 512), ART, 'icon-512.png')

# Phones show the middle 72 of 108 units, and may cut that to a circle.
AROUND = SIZE * (108 / 72 - 1) / 2
WIDE = f'{-AROUND} {-AROUND} {SIZE + 2 * AROUND} {SIZE + 2 * AROUND}'
in_front = svg(SIZE, SIZE, mark, WIDE)
one_colour = zoomed(
    stack(lambda place: f'<path fill-rule="evenodd" fill="white" d="{sheet_shape()} {lock()}" transform="{place}"/>'))
tinted = svg(SIZE, SIZE, one_colour, WIDE)
old_icon = svg(SIZE, SIZE, ground_(225, 30) + g(mark, f'translate({SIZE * .03} {SIZE * .03}) scale(.94)'))
icons = os.path.join(ASSETS, 'launcher-icons')
save(render(in_front, 1024), icons, 'icon-foreground.png')
save(render(tinted, 1024), icons, 'icon-monochrome-foreground.png')
save(render(logo, 1024), icons, 'icon.png')
for name, k in (('mdpi', 1), ('hdpi', 1.5), ('xhdpi', 2), ('xxhdpi', 3), ('xxxhdpi', 4)):
    save(render(old_icon, int(48 * k)), RES, f'mipmap-{name}/icon_sheets.png')
    save(render(in_front, int(108 * k)), RES, f'drawable-{name}/icon_sheets_foreground.png')
    save(render(tinted, int(108 * k)), RES, f'drawable-{name}/icon_sheets_monochrome.png')
# The ground covers all 108 units, but its colours are those of the middle 72.
open(os.path.join(RES, 'drawable/icon_sheets_background.xml'), 'w').write('''<?xml version="1.0" encoding="utf-8"?>
<!-- Made by art/make_art.py -->
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:aapt="http://schemas.android.com/aapt"
    android:width="108dp" android:height="108dp"
    android:viewportWidth="108" android:viewportHeight="108">
    <path android:pathData="M0,0h108v108h-108z">
        <aapt:attr name="android:fillColor">
            <gradient android:type="linear" android:startX="54" android:startY="18" android:endX="54" android:endY="90">
                <item android:offset="0" android:color="#FF3AA8FF"/>
                <item android:offset="0.45" android:color="#FF0A84FF"/>
                <item android:offset="1" android:color="#FF0057F0"/>
            </gradient>
        </aapt:attr>
    </path>
</vector>
''')
