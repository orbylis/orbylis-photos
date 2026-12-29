# Orbylis Photos

The photo app of Orbylis Desktop (`org.orbylis.photos`): import photos from folders and cameras, organize them by
event and tag, and edit them without changing the originals.

Orbylis Photos originated as [elementary Photos](https://github.com/elementary/photos), has been heavily modified and is maintained by Orbylis. It started from upstream commit
`8ecbad08` (after 8.0.2), which in turn descends from Yorba's Shotwell. It is versioned with the platform. Upstream
changes are merged by hand:

```bash
git fetch upstream
git merge upstream/master
```

Changes are not sent to elementary.

## Tests

```bash
meson setup build
meson test -C build
```
