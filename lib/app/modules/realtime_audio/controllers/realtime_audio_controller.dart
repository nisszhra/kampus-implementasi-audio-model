import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

class RealtimeAudioController extends GetxController {
  final _audioRecorder = AudioRecorder();
  StreamSubscription<Uint8List>? _audioStreamSubscription;
  Interpreter? _interpreter;
  List<String> _labels = [];

  final isRecording = false.obs;
  final predictedLabel = "Loading...".obs;
  final confidence = 0.0.obs;
  final categoryScores = <String, double>{}.obs;

  int _sampleRate = 16000;
  int _expectedInputSize = 15600;
  
  List<int> _audioBuffer = [];

  @override
  void onInit() {
    super.onInit();
    _loadModelAndLabels();
  }

  @override
  void onClose() {
    _stopRecording();
    _audioRecorder.dispose();
    _interpreter?.close();
    super.onClose();
  }

  Future<void> _loadModelAndLabels() async {
    try {
      final labelData = await rootBundle.loadString('assets/ml/labels.txt');
      _labels = labelData.split('\n').where((line) => line.isNotEmpty)
          .map((line) => line.split(' ').sublist(1).join(' ')).toList();

      // Initialize scores with 0.0
      categoryScores.assignAll({for (var label in _labels) label: 0.0});

      _interpreter = await Interpreter.fromAsset('assets/ml/soundclassifier_with_metadata.tflite');
      
      // Dynamically get expected input size from model
      final inputShape = _interpreter!.getInputTensor(0).shape;
      _expectedInputSize = inputShape.reduce((a, b) => a > b ? a : b);
      
      // Adjust sample rate based on input size
      // TM models use ~15600 for 16kHz and ~44000 for 44.1kHz
      if (_expectedInputSize > 20000) {
        _sampleRate = 44100;
      } else {
        _sampleRate = 16000;
      }
      
      _interpreter!.allocateTensors();
      predictedLabel.value = "Ready to record";
    } catch (e) {
      predictedLabel.value = "Failed to load model: $e";
    }
  }

  Future<void> toggleRecording() async {
    if (isRecording.value) {
      await _stopRecording();
    } else {
      await _startRecording();
    }
  }

  Future<void> _startRecording() async {
    try {
      var status = await Permission.microphone.request();
      if (status != PermissionStatus.granted) {
        predictedLabel.value = "Microphone permission denied";
        return;
      }

      if (await _audioRecorder.hasPermission()) {
        final stream = await _audioRecorder.startStream(RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: _sampleRate,
          numChannels: 1,
        ));

        _audioBuffer.clear();
        isRecording.value = true;
        predictedLabel.value = "Listening...";

        _audioStreamSubscription = stream.listen((Uint8List data) {
          _processAudioData(data);
        });
      }
    } catch (e) {
      predictedLabel.value = "Error starting record: $e";
    }
  }

  Future<void> _stopRecording() async {
    await _audioStreamSubscription?.cancel();
    _audioStreamSubscription = null;
    await _audioRecorder.stop();
    isRecording.value = false;
    predictedLabel.value = "Ready to record";
    confidence.value = 0.0;
    categoryScores.clear();
  }

  void _processAudioData(Uint8List data) {
    try {
      // Create a copy to ensure alignment and avoid issues with shared buffers
      final Int16List int16Data = Uint8List.fromList(data).buffer.asInt16List();
      _audioBuffer.addAll(int16Data);

      if (_audioBuffer.length >= _expectedInputSize) {
        // Take the latest window of audio
        List<int> samplesToProcess = _audioBuffer.sublist(_audioBuffer.length - _expectedInputSize);
        
        // Keep 50% overlap for smoother detection
        int keepLength = _expectedInputSize ~/ 2;
        _audioBuffer = _audioBuffer.sublist(_audioBuffer.length - keepLength);
        
        _runInference(samplesToProcess);
      }
    } catch (e) {
      print("Error processing audio: $e");
    }
  }

  void _runInference(List<int> pcmData) {
    if (_interpreter == null || _labels.isEmpty) return;

    try {
      final inputData = List<double>.filled(_expectedInputSize, 0.0);
      for (int i = 0; i < pcmData.length; i++) {
        if (i < inputData.length) {
          inputData[i] = pcmData[i] / 32768.0;
        }
      }

      final inputShape = _interpreter!.getInputTensor(0).shape;
      Object input;
      
      if (inputShape.length == 3) {
        // [1, steps, 1]
        input = [inputData.map((e) => [e]).toList()];
      } else if (inputShape.length == 2) {
        // [1, steps]
        input = [inputData];
      } else {
        input = inputData;
      }
      
      final outputShape = _interpreter!.getOutputTensor(0).shape;
      final output = List.generate(1, (i) => List<double>.filled(outputShape.last, 0.0));

      _interpreter!.run(input, output);
      
      final probabilities = output[0];
      
      Map<String, double> newScores = {};
      double maxProb = 0.0;
      int maxIndex = -1;
      
      for (int i = 0; i < probabilities.length; i++) {
        if (i < _labels.length) {
          double score = probabilities[i];
          newScores[_labels[i]] = score;
          if (score > maxProb) {
            maxProb = score;
            maxIndex = i;
          }
        }
      }

      categoryScores.assignAll(newScores);

      if (maxIndex != -1) {
        predictedLabel.value = _labels[maxIndex];
        confidence.value = maxProb;
      }
    } catch (e) {
      predictedLabel.value = "Inference error: $e";
      print("Inference error: $e");
    }
  }
}