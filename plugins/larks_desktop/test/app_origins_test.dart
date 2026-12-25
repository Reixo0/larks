import 'package:larks_desktop/src/core/state/app_origins.dart';
import 'package:test/test.dart';

void main() {
  const camera = 1, gallery = 2, files = 3;
  late AppOrigins origins;
  late Set<int> open;
  int? back(int app) {
    open.remove(app);
    final to = origins.returnFrom(app, isOpen: open.contains);
    origins.retainOpen(open.contains);
    return to;
  }

  setUp(() {
    origins = AppOrigins();
    open = {camera, gallery, files};
  });

  test('closing an app returns to the one that opened it', () {
    origins.opened(gallery, from: camera);
    expect(back(gallery), camera);
    expect(back(camera), isNull);
  });

  test('an app opened from home or picked again leads home', () {
    origins.opened(gallery, from: camera);
    origins.opened(gallery, from: null);
    expect(back(gallery), isNull);
    open.add(gallery);
    origins.opened(gallery, from: camera);
    origins.picked(gallery);
    expect(back(gallery), isNull);
  });

  test('a chain goes back one app at a time', () {
    origins.opened(gallery, from: camera);
    origins.opened(files, from: gallery);
    expect(back(files), gallery);
    expect(back(gallery), camera);
  });

  test('an app that closed on the way is skipped', () {
    origins.opened(gallery, from: camera);
    origins.opened(files, from: gallery);
    open.remove(gallery);
    origins.retainOpen(open.contains);
    expect(back(files), camera);
  });

  test('two apps that opened each other end at home', () {
    origins.opened(gallery, from: camera);
    origins.opened(camera, from: gallery);
    expect(back(camera), gallery);
    expect(back(gallery), isNull);
  });

  test('its own second window or dialog is not an origin of itself', () {
    origins.opened(gallery, from: camera);
    origins.opened(gallery, from: gallery);
    expect(back(gallery), camera);
  });
}
