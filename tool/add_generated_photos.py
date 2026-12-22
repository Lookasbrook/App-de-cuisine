#!/usr/bin/env python3
"""Adopt AI-made dish pictures, each looked at first: only the food, never a person, not even a hand.

Usage: add_generated_photos.py <dish id>=<picture> [...]; then run dish_photos.py and seed_dishes.py.
"""
import json
import sys

from PIL import Image

from dish_photos import PHOTOS, ROOT, frame

path = ROOT / 'tool/dish_photos.json'
entries = json.loads(path.read_text())
names = {s['id']: s['nom'] for c in json.loads((ROOT / 'seed/cuisines.json').read_text()) for s in c['specialites']}
for arg in sys.argv[1:]:
    dish, source = arg.split('=', 1)
    frame(Image.open(source).convert('RGB'), None).save(
        PHOTOS / f'{dish}.jpg', quality=82, optimize=True, progressive=True)
    entries[dish] = {'titre': names[dish], 'auteur': 'Image créée par IA (Gemini)', 'licence': 'image d’illustration',
                     'page': '', 'generated': True}
path.write_text(json.dumps(entries, ensure_ascii=False, indent=1) + '\n')
