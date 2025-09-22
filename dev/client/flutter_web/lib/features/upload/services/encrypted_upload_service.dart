import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/encryption/encryption_service.dart';
import '../../../core/encryption/key_manager.dart';
import '../../files/models/file_model.dart';

class EncryptedUploadService {
  final DioClient _dioClient = DioClient.instance;

  /// Uploads a file with end-to-end encryption
  Future<UploadResponse> uploadEncryptedFile(
    PlatformFile file, {
    Function(double)? onProgress,
    Map<String, dynamic>? metadata,
    String? customEncryptionPassword,
  }) async {
    try {
      _validateFile(file);

      // Get encryption password
      final encryptionPassword = customEncryptionPassword ?? 
          await KeyManager.getEncryptionPassword();
      
      if (encryptionPassword == null) {
        throw 'Encryption password not available. Please set up encryption first.';
      }

      // Show encryption progress
      onProgress?.call(0.1); // 10% - Starting encryption

      // Encrypt the file
      final fileBytes = file.bytes!;
      final encryptedContainer = EncryptionService.createEncryptedContainer(
        fileBytes,
        encryptionPassword,
        file.name,
      );

      onProgress?.call(0.3); // 30% - Encryption complete

      // Prepare encrypted file for upload
      final encryptedFileName = '${file.name}.encrypted';
      final formData = FormData.fromMap({
        'file': MultipartFile.fromBytes(
          encryptedContainer.containerBytes,
          filename: encryptedFileName,
        ),
        'encrypted': 'true', // Flag to indicate this is an encrypted file
        'originalFileName': file.name,
        'encryptionMetadata': encryptedContainer.metadata.toJson(),
        if (metadata != null) 'metadata': metadata,
      });

      onProgress?.call(0.4); // 40% - Starting upload

      final response = await _dioClient.upload(
        AppConstants.uploadEndpoint,
        formData: formData,
        onSendProgress: (sent, total) {
          if (onProgress != null && total > 0) {
            // Map upload progress to 40%-100% range
            final uploadProgress = (sent / total) * 0.6 + 0.4;
            onProgress(uploadProgress);
          }
        },
      );

      return UploadResponse.fromJson(response.data);
    } on DioException catch (e) {
      throw _handleError(e);
    } catch (e) {
      if (e is EncryptionException) {
        throw 'Encryption failed: ${e.message}';
      }
      throw 'Upload failed: $e';
    }
  }

  /// Uploads a file without encryption (fallback)
  Future<UploadResponse> uploadPlaintextFile(
    PlatformFile file, {
    Function(double)? onProgress,
    Map<String, dynamic>? metadata,
  }) async {
    try {
      _validateFile(file);

      final formData = FormData.fromMap({
        'file': MultipartFile.fromBytes(
          file.bytes!,
          filename: file.name,
        ),
        'encrypted': 'false', // Flag to indicate this is a plaintext file
        if (metadata != null) 'metadata': metadata,
      });

      final response = await _dioClient.upload(
        AppConstants.uploadEndpoint,
        formData: formData,
        onSendProgress: (sent, total) {
          if (onProgress != null && total > 0) {
            onProgress(sent / total);
          }
        },
      );

      return UploadResponse.fromJson(response.data);
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  /// Automatically chooses between encrypted and plaintext upload based on settings
  Future<UploadResponse> uploadFile(
    PlatformFile file, {
    Function(double)? onProgress,
    Map<String, dynamic>? metadata,
    bool? forceEncryption,
  }) async {
    final encryptionEnabled = forceEncryption ?? await KeyManager.isEncryptionEnabled();
    
    if (encryptionEnabled) {
      return uploadEncryptedFile(
        file,
        onProgress: onProgress,
        metadata: metadata,
      );
    } else {
      return uploadPlaintextFile(
        file,
        onProgress: onProgress,
        metadata: metadata,
      );
    }
  }

  /// Uploads multiple files with encryption
  Future<List<UploadResponse>> uploadMultipleFiles(
    List<PlatformFile> files, {
    Function(int, double)? onProgress,
    Map<String, dynamic>? metadata,
    bool? forceEncryption,
  }) async {
    final results = <UploadResponse>[];
    
    for (int i = 0; i < files.length; i++) {
      try {
        final result = await uploadFile(
          files[i],
          onProgress: (progress) {
            onProgress?.call(i, progress);
          },
          metadata: metadata,
          forceEncryption: forceEncryption,
        );
        results.add(result);
      } catch (e) {
        rethrow;
      }
    }
    
    return results;
  }

  /// Sets up encryption for a user during upload
  Future<void> setupEncryptionForUpload(String email, String password) async {
    await KeyManager.setupAutomaticEncryption(email, password);
  }

  /// Checks if encryption is available and configured
  Future<bool> isEncryptionReady() async {
    return await KeyManager.isEncryptionEnabled() && 
           await KeyManager.getEncryptionPassword() != null;
  }

  /// Gets encryption status information
  Future<EncryptionStatus> getEncryptionStatus() async {
    final enabled = await KeyManager.isEncryptionEnabled();
    final hasPassword = await KeyManager.getEncryptionPassword() != null;
    
    return EncryptionStatus(
      enabled: enabled,
      configured: hasPassword,
      ready: enabled && hasPassword,
    );
  }

  void _validateFile(PlatformFile file) {
    if (file.bytes == null) {
      throw 'File data is not available';
    }

    if (file.size > AppConstants.maxFileSize) {
      final maxSizeMB = AppConstants.maxFileSize / (1024 * 1024);
      throw 'File size exceeds maximum limit of ${maxSizeMB.toStringAsFixed(0)}MB';
    }

    final fileExtension = file.extension?.toLowerCase();
    if (fileExtension == null) {
      throw 'File type could not be determined';
    }

    final mimeType = _getMimeType(fileExtension);
    if (mimeType == null || !AppConstants.allowedFileTypes.contains(mimeType)) {
      throw 'File type .$fileExtension is not allowed';
    }
  }

  String? _getMimeType(String extension) {
    final mimeTypes = {
      'jpg': 'image/jpeg',
      'jpeg': 'image/jpeg',
      'png': 'image/png',
      'gif': 'image/gif',
      'webp': 'image/webp',
      'svg': 'image/svg+xml',
      'pdf': 'application/pdf',
      'txt': 'text/plain',
      'csv': 'text/csv',
      'mp4': 'video/mp4',
      'webm': 'video/webm',
      'mp3': 'audio/mp3',
      'wav': 'audio/wav',
      'zip': 'application/zip',
    };
    return mimeTypes[extension];
  }

  String _handleError(DioException e) {
    if (e.response != null) {
      final statusCode = e.response!.statusCode;
      final data = e.response!.data;
      
      switch (statusCode) {
        case 400:
          return data['message'] ?? 'Invalid file or request';
        case 401:
          return 'Authentication required';
        case 413:
          return 'File too large';
        case 415:
          return 'File type not supported';
        case 422:
          return 'File validation failed';
        case 500:
          return 'Server error during upload';
        default:
          return data['message'] ?? 'Upload failed';
      }
    } else if (e.type == DioExceptionType.connectionTimeout) {
      return 'Upload timeout. Please check your connection.';
    } else if (e.type == DioExceptionType.sendTimeout) {
      return 'Upload timeout. File may be too large.';
    } else {
      return 'Network error during upload. Please try again.';
    }
  }
}

/// Represents the encryption status of the upload service
class EncryptionStatus {
  final bool enabled;
  final bool configured;
  final bool ready;

  const EncryptionStatus({
    required this.enabled,
    required this.configured,
    required this.ready,
  });

  bool get needsSetup => enabled && !configured;
  bool get canUpload => !enabled || (enabled && configured);

  @override
  String toString() {
    if (!enabled) return 'Encryption disabled';
    if (!configured) return 'Encryption not configured';
    if (ready) return 'Encryption ready';
    return 'Unknown encryption status';
  }
}