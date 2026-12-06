# Mockup generators

Python scripts that write the HTML mockups shown on the design canvas. They are the exact source of the values in `../dial-style.md`.

- `gen.py`: original Dial live workout and rest screens (dark and light).
- `gen2.py`: original Dial start, history, progress and settings.
- `gen3.py`: "Dial Heat" (rejected as tacky; kept because `gen4.py` reuses its barbell-plates drawing).
- `gen4.py`: **Dial Warm** live workout and rest (the approved style). Palettes are `W` (dark) and `L` (light).
- `gen5.py`: Dial Warm start, history, progress and settings.

Run from this folder (needs network for Google Fonts when rendering):

```
mkdir -p out
python3 gen.py && python3 gen2.py && python3 gen3.py && python3 gen4.py && python3 gen5.py
google-chrome --headless=new --hide-scrollbars --force-device-scale-factor=2 \
  --window-size=390,844 --screenshot=WarmLog.png out/WarmLog.dc.html
```

Always render and look at a mockup before showing it. Every mockup that was sent without being looked at first was rejected.
