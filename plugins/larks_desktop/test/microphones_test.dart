import 'package:larks_desktop/src/desktop/microphones.dart';
import 'package:test/test.dart';

void main() {
  test('microphones, with the one in use', () {
    const dump = '''
[{"id":7,"type":"PipeWire:Interface:Node","info":{"props":{"media.class":"Audio/Source","node.name":"b","node.description":"Built-in Audio Headset microphone"}}},
{"id":8,"type":"PipeWire:Interface:Node","info":{"props":{"media.class":"Audio/Source","node.name":"a","node.description":"Built-in Audio Bottom microphone"}}},
{"id":9,"type":"PipeWire:Interface:Node","info":{"props":{"media.class":"Audio/Sink","node.name":"c"}}},
{"id":10,"type":"PipeWire:Interface:Node","info":null},
{"id":3,"props":{"metadata.name":"settings"},"metadata":[]},
{"id":4,"props":{"metadata.name":"default"},"metadata":[{"subject":0,"key":"default.audio.source","type":"Spa:String:JSON","value":{"name":"a"}}]}]''';
    expect(microphonesOf(dump), [
      (id: 8, name: 'a', label: 'Bottom microphone', active: true),
      (id: 7, name: 'b', label: 'Headset microphone', active: false),
    ]);
    expect(microphonesOf('nothing'), isEmpty);
    expect(microphonesOf('{}'), isEmpty);
  });
}
