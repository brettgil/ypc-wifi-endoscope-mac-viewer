# YPC WiFi Endoscope Viewer for Mac

**Landed here because your WiFi endoscope's app no longer works?** This is a free native macOS app for cheap
WiFi endoscopes / borescopes / inspection cameras whose companion app was **"moqo view"** (Android, `com.xbcmmoqo2`)
and that broadcast a WiFi network named **`YPC_xxxxxx`**. They're sold under brands such as **Dr.meter**,
**KERUI**, **Inskam** and many unbranded listings (often "YPC99"). Apps like Mo-View, WiFi View or WiFi iSee
showed only a black screen for us. This app shows live video.

A small native Mac app that shows live video from cheap "YPC_xxxxxx" WiFi endoscopes / borescopes, so you don't need the phone app.

## Compatible scopes

Tested with a scope that broadcasts a WiFi network named `YPC_0AA06D`. Scopes from the same family (often sold as YPC99-type WiFi borescopes) should work too. To check yours: it creates its own WiFi hotspot named `YPC_` plus 6 characters, and the default password is usually `12345678`.

## How it works

- The scope is a WiFi access point at `192.168.1.1`.
- It runs a tiny web server (Boa 0.94) on TCP port **36299**. That is the only open port.
- `GET http://192.168.1.1:36299/snapshot.cgi?user=admin&pwd=` returns one 640×480 JPEG, in about 0.25 s.
- The app requests frames **one at a time** (never overlapping) and shows them as live video, at roughly 3–4 fps.

## Build

Requires the Xcode Command Line Tools (`xcode-select --install`).

```bash
./build.sh
cp -R Endoscope.app ~/Applications/
```

The first time, right-click **Endoscope.app → Open**, because the app is ad-hoc signed. Allow local network access if macOS asks.

## Use

1. Turn the scope on and join its WiFi (`YPC_xxxxxx`, password `12345678`) from your Mac.
2. Open **Endoscope**.

The toolbar buttons:

- **Snapshot** (or press Space): saves a JPEG at the camera's resolution to `~/Pictures/Endoscope`.
- **Rotate**: turns the picture 90°. **Mirror**: flips it.
- **Photos Folder**: opens the snapshot folder.
- **Reconnect**: retries after the connection drops.

The host and port can be overridden with the `SCOPE_HOST` / `SCOPE_PORT` environment variables.

While on the scope's WiFi your Mac has no internet access. Switch back when you're done.
