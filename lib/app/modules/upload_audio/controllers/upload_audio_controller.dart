import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

class UploadAudioController extends GetxController {
  Interpreter? _interpreter;
  List<String> _labels = [];

  final selectedFileName = "No file selected".obs;
  final predictedLabel = "Select a WAV file".obs;
  final confidence = 0.0.obs;
  final categoryScores = <String, double>{}.obs;
  final isProcessing = false.obs;
  
  Uint8List? _audioData;

  int _expectedInputSize = 15600;

  @override
  void onInit() {
    super.onInit();
    _loadModelAndLabels();
  }

  @override
  void onClose() {
    _interpreter?.close();
    super.onClose();
  }

  Future<void> _loadModelAndLabels() async {
    try {
      final labelData = await rootBundle.loadString('assets/ml/labels.txt');
      _labels = labelData.split('\n').where((line) => line.isNotEmpty)
          .map((line) => line.split(' ').sublist(1).join(' ')).toList();

      _interpreter = await Interpreter.fromAsset('assets/ml/soundclassifier_with_metadata.tflite');
      
      // Dynamically get expected input size from model
      final inputShape = _interpreter!.getInputTensor(0).shape;
      // Most audio models have a shape like [1, 15600, 1] or [1, 15600]
      // We look for the largest dimension
      _expectedInputSize = inputShape.reduce((a, b) => a > b ? a : b);
      
      _interpreter!.allocateTensors();
    } catch (e) {
      predictedLabel.value = "Failed to load model: $e";
    }
  }

  Future<void> pickFile() async {
    try {
      FilePickerResult? result = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['wav'],
      );

      if (result != null && result.files.isNotEmpty) {
        String? path = result.files.first.path;
        if (path != null) {
          selectedFileName.value = result.files.first.name;
          predictedLabel.value = "File selected. Ready to detect.";
          confidence.value = 0.0;
          categoryScores.clear();

          File file = File(path);
          _audioData = await file.readAsBytes();
        }
      }
    } catch (e) {
      predictedLabel.value = "Error picking file: $e";
    }
  }

  Future<void> classifyFile() async {
    if (_audioData == null) {
      predictedLabel.value = "Please select a file first";
      return;
    }

    try {
      isProcessing.value = true;
      predictedLabel.value = "Detecting...";
      
      int headerSize = 44; // WAV header
      if (_audioData!.length <= headerSize) {
        predictedLabel.value = "Invalid audio file";
        isProcessing.value = false;
        return;
      }

      Uint8List rawData = _audioData!.sublist(headerSize);
      // Ensure the length is even for Int16 conversion
      int length = (rawData.length ~/ 2) * 2;
      Int16List int16Data = rawData.buffer.asInt16List(rawData.offsetInBytes, length ~/ 2);

      List<int> samplesToProcess = [];
      if (int16Data.length >= _expectedInputSize) {
        samplesToProcess = int16Data.sublist(0, _expectedInputSize);
      } else {
        samplesToProcess = int16Data.toList();
        while (samplesToProcess.length < _expectedInputSize) {
          samplesToProcess.add(0);
        }
      }

      _runInference(samplesToProcess);
      isProcessing.value = false;
    } catch (e) {
      predictedLabel.value = "Error during detection: $e";
      isProcessing.value = false;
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

      // Determine the exact input shape required by the model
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
    }
  }
}