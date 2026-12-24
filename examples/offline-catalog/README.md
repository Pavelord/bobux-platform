# Offline catalog component example

This is a **standalone component example**, not the Bobux client, winter event, studio, launcher, marketplace or backend. It executes the exact reviewed catalog virtualization module against 640 original synthetic records and procedural color swatches. It has no network requests, autoloads, account session, payments, currency, third-party assets or audio. No security bypass is implemented.

Open this directory (not the parent source-only repository) as a Godot 4.7 project. Run the demo. Scroll or use Top/Middle/Bottom to inspect the virtual grid, including actual mounted/recycled card counters.

For the isolated automated check, set a fresh temporary application-data directory containing `offline-catalog-fixture-` in its path, then run:

```
godot --headless --path . --script validate.gd
```

The test checks the actual scene, 640 logical items, bounded mounted controls and correct identities when jumping to either end and back. It does not establish full-game performance or runtime compatibility.
