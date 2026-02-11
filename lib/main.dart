import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:io';
import 'package:open_filex/open_filex.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: DownloadPage(),
    );
  }
}

class DownloadPage extends StatefulWidget {
  const DownloadPage({super.key});

  @override
  State<DownloadPage> createState() => _DownloadPageState();
}

class _DownloadPageState extends State<DownloadPage> {
  final TextEditingController urlController = TextEditingController();

  String? lastDownloadedFilePath;

  String type = "video";
  String quality = "best";
  String status = "Idle";

  bool isDownloading = false;
  double progress = 0.0;

  // 🔴 CHANGE THIS TO YOUR PC Wi-Fi IP
  final String baseUrl = "https://fastapi-yt.onrender.com";

  @override
  void dispose() {
    urlController.dispose();
    super.dispose();
  }

  Future<void> startDownload() async {
    if (urlController.text.isEmpty) {
      setState(() => status = "Please enter a URL");
      return;
    }

    setState(() {
      isDownloading = true;
      progress = 0.0;
      status = "Starting...";
    });

    try {
      final response = await http.post(
        Uri.parse("$baseUrl/download"),
        headers: {"Content-Type": "application/json"},
        body: jsonEncode({
          "url": urlController.text,
          "type": type,
          "quality": quality,
        }),
      );

      if (response.statusCode != 200) {
        throw Exception("Backend error");
      }

      final taskId = jsonDecode(response.body)["task_id"];
      pollProgress(taskId);
    } catch (e) {
      setState(() {
        isDownloading = false;
        status = "Cannot connect to backend";
      });
    }
  }

  Future<void> downloadToPhone(String taskId) async {
    try {
      final request = http.Request(
        'GET',
        Uri.parse("$baseUrl/download-file/$taskId"),
      );
      final response = await request.send();

      if (response.statusCode != 200) {
        setState(() => status = "Failed to download file");
        return;
      }

      // Extract filename
      String fileName = "video.mp4";
      final contentDisposition = response.headers['content-disposition'];
      if (contentDisposition != null &&
          contentDisposition.contains('filename=')) {
        fileName = contentDisposition.split('filename=')[1].replaceAll('"', '');
      }

      final downloadsDir = Directory('/storage/emulated/0/Download');
      final file = File("${downloadsDir.path}/$fileName");
      final sink = file.openWrite();

      setState(() => status = "Saving to Downloads...");

      await response.stream.pipe(sink);
      await sink.close();

      setState(() {
        status = "Saved to Downloads";
        lastDownloadedFilePath = file.path;
      });
    } catch (e) {
      setState(() => status = "Connection lost while saving file");
    }
  }

  Future<void> pollProgress(String taskId) async {
    while (true) {
      try {
        final res = await http.get(Uri.parse("$baseUrl/progress/$taskId"));

        if (res.statusCode != 200) {
          throw Exception("Progress fetch failed");
        }

        final value = jsonDecode(res.body)["progress"];

        setState(() {
          progress = value / 100;
          status = value < 100
              ? "Downloading on PC: ${value.toStringAsFixed(1)}%"
              : "Processing video…";
        });

        // ✅ When PC download is finished
        if (value >= 100) {
          setState(() {
            isDownloading = false;
            status = "Downloading to phone...";
          });

          // 🔽 Download file from PC to phone
          await downloadToPhone(taskId);

          break;
        }

        // ⏳ Poll every 1 second
        await Future.delayed(const Duration(seconds: 1));
      } catch (e) {
        setState(() {
          isDownloading = false;
          status = "Connection lost while downloading";
        });
        break;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("YouTube Downloader")),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: urlController,
              enabled: !isDownloading,
              decoration: const InputDecoration(
                labelText: "YouTube URL",
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),

            DropdownButtonFormField<String>(
              initialValue: type,
              decoration: const InputDecoration(
                labelText: "Type",
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: "video", child: Text("Video")),
                DropdownMenuItem(value: "audio", child: Text("Audio")),
              ],
              onChanged: isDownloading
                  ? null
                  : (v) => setState(() => type = v!),
            ),

            const SizedBox(height: 16),

            DropdownButtonFormField<String>(
              initialValue: quality,
              decoration: const InputDecoration(
                labelText: "Quality",
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: "best", child: Text("Best")),
                DropdownMenuItem(value: "1080", child: Text("1080p")),
                DropdownMenuItem(value: "720", child: Text("720p")),
                DropdownMenuItem(value: "192", child: Text("192 kbps")),
                DropdownMenuItem(value: "128", child: Text("128 kbps")),
              ],
              onChanged: isDownloading
                  ? null
                  : (v) => setState(() => quality = v!),
            ),

            const SizedBox(height: 20),

            ElevatedButton(
              onPressed: isDownloading ? null : startDownload,
              child: const Text("Download"),
            ),

            const SizedBox(height: 20),

            if (isDownloading)
              LinearProgressIndicator(
                value: progress > 0 && progress < 1 ? progress : null,
              ),

            const SizedBox(height: 8),
            Text(status, textAlign: TextAlign.center),
            if (lastDownloadedFilePath != null) ...[
              const SizedBox(height: 12),
              ElevatedButton.icon(
                icon: const Icon(Icons.play_arrow),
                label: const Text("Open last download"),
                onPressed: () {
                  OpenFilex.open(lastDownloadedFilePath!);
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
