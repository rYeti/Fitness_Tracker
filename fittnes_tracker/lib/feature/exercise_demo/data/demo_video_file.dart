// Conditional export, for the reason `chat_attachment_file.dart` is one:
// `dart:io` cannot be imported in code compiled for web at all. Web never
// reaches the real function: a picked file there arrives as bytes.
export 'demo_video_file_stub.dart'
    if (dart.library.io) 'demo_video_file_io.dart';
