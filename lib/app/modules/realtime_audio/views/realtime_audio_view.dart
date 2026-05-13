import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../controllers/realtime_audio_controller.dart';

class RealtimeAudioView extends GetView<RealtimeAudioController> {
  const RealtimeAudioView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Realtime Audio Classification')),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(height: 40),
              Obx(() => AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: controller.isRecording.value ? Colors.red.withOpacity(0.1) : Colors.grey.withOpacity(0.1),
                ),
                child: Icon(
                  controller.isRecording.value ? Icons.mic : Icons.mic_none,
                  size: 80,
                  color: controller.isRecording.value ? Colors.red : Colors.grey,
                ),
              )),
              const SizedBox(height: 32),
              Obx(() => Text(
                controller.isRecording.value ? "Listening..." : "Ready to Record",
                style: const TextStyle(fontSize: 18, color: Colors.grey),
              )),
              const SizedBox(height: 8),
              Obx(() => Text(
                controller.predictedLabel.value,
                style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Colors.deepPurple),
                textAlign: TextAlign.center,
              )),
              const SizedBox(height: 32),
              Obx(() => controller.categoryScores.isNotEmpty
                  ? Card(
                      elevation: 4,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          children: controller.categoryScores.entries.map((entry) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(entry.key, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                                      Text('${(entry.value * 100).toStringAsFixed(1)}%', style: const TextStyle(color: Colors.deepPurple, fontWeight: FontWeight.bold)),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: LinearProgressIndicator(
                                      value: entry.value,
                                      backgroundColor: Colors.deepPurple.withOpacity(0.1),
                                      color: entry.key == controller.predictedLabel.value ? Colors.deepPurple : Colors.grey[400],
                                      minHeight: 12,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    )
                  : const SizedBox.shrink()),
              const SizedBox(height: 48),
              Obx(() => SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton.icon(
                  onPressed: controller.toggleRecording,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: controller.isRecording.value ? Colors.red : Colors.deepPurple,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  icon: Icon(controller.isRecording.value ? Icons.stop : Icons.play_arrow),
                  label: Text(
                    controller.isRecording.value ? 'Stop Recording' : 'Start Recording',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
              )),
            ],
          ),
        ),
      ),
    );
  }
}