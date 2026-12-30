// What the Gizmos menu calls a kind of icon: the name it was given, or one
// made from its id, for a kit that gives none.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_editor_core/just_editor_core.dart';

void main() {
  EditorMarker marker(String id, [String? name]) => EditorMarker(
    id: id,
    name: name,
    components: const [],
    icon: const IconData(0xe3ab),
    color: const Color(0xFFFFFFFF),
  );

  test('its name, or its id in words', () {
    expect(EditorMarker.cameras.name, 'Cameras');
    expect(marker('light', 'Lights').name, 'Lights');
    expect(marker('trafficJunction').name, 'Traffic junction');
    expect(marker('nav.link_area').name, 'Nav link area');
  });
}
