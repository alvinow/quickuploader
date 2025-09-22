import 'dart:typed_data';
import 'dart:html' as html;
import 'package:dio/dio.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/encryption/encryption_service.dart';
import '../../../core/encryption/key_manager.dart';
import '../models/file_model.dart';

class EncryptedFileService {
  final DioClient _dioClient = DioClient.instance;
  
  /// Gets file information by ID
  Future<FileItem> getFileById(String fileId) async {
    try {
      final response = await _dioClient.get('${AppConstants.uploadEndpoint}/$fileId');
      return FileItem.fromJson(response.data);
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  /// Downloads and decrypts an encrypted file
  Future<Uint8List> downloadAndDecryptFile(
    String fileId, {
    String? customDecryptionPassword,
    Function(double)? onProgress,
  }) async {
    try {
      // Get file information to check if it's encrypted
      final fileItem = await getFileById(fileId);
      
      if (!fileItem.isEncrypted) {
        throw 'File is not encrypted';
      }

      // Get decryption password
      final decryptionPassword = customDecryptionPassword ?? 
          await KeyManager.getEncryptionPassword();
      
      if (decryptionPassword == null) {
        throw 'Decryption password not available. Please enter your encryption password.';
      }

      onProgress?.call(0.1); // 10% - Starting download

      // Download the encrypted file
      final downloadUrl = '${AppConstants.baseUrl}${AppConstants.uploadEndpoint}/$fileId/download';
      final response = await _dioClient.downloadBytes(
        downloadUrl,
        onReceiveProgress: (received, total) {
          if (onProgress != null && total > 0) {
            // Map download progress to 10%-70% range
            final downloadProgress = (received / total) * 0.6 + 0.1;
            onProgress(downloadProgress);
          }
        },
      );

      onProgress?.call(0.7); // 70% - Download complete, starting decryption

      // Decrypt the file
      final encryptedBytes = response.data as Uint8List;
      final decryptedData = EncryptionService.extractFromEncryptedContainer(
        encryptedBytes,
        decryptionPassword,
      );

      onProgress?.call(1.0); // 100% - Decryption complete

      return decryptedData;
    } on DioException catch (e) {
      throw _handleError(e);
    } catch (e) {
      if (e is EncryptionException) {
        throw 'Decryption failed: ${e.message}';
      }
      throw 'Download and decrypt failed: $e';
    }
  }

  /// Downloads a plaintext file
  Future<Uint8List> downloadPlaintextFile(
    String fileId, {
    Function(double)? onProgress,
  }) async {
    try {
      final downloadUrl = '${AppConstants.baseUrl}${AppConstants.uploadEndpoint}/$fileId/download';
      final response = await _dioClient.downloadBytes(
        downloadUrl,
        onReceiveProgress: (received, total) {
          if (onProgress != null && total > 0) {
            onProgress(received / total);
          }
        },
      );

      return response.data as Uint8List;
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  /// Automatically chooses between encrypted and plaintext download
  Future<Uint8List> downloadFile(
    String fileId, {
    Function(double)? onProgress,
    String? customDecryptionPassword,
  }) async {
    try {
      // Get file information to determine if it's encrypted
      final fileItem = await getFileById(fileId);
      
      if (fileItem.isEncrypted) {
        return await downloadAndDecryptFile(
          fileId,
          customDecryptionPassword: customDecryptionPassword,
          onProgress: onProgress,
        );
      } else {
        return await downloadPlaintextFile(
          fileId,
          onProgress: onProgress,
        );
      }
    } catch (e) {
      rethrow;
    }
  }

  /// Gets the original file name from encrypted metadata
  Future<String> getOriginalFileName(String fileId) async {
    try {
      final fileItem = await getFileById(fileId);
      
      if (fileItem.isEncrypted && fileItem.encryptionMetadata != null) {
        // Try to get original name from encryption metadata
        final metadata = fileItem.encryptionMetadata!;
        return metadata['originalFileName'] ?? fileItem.originalName;
      }
      
      return fileItem.originalName;
    } catch (e) {
      throw 'Failed to get original file name: $e';
    }
  }

  /// Creates a preview URL for file preview (handles both encrypted and plaintext)
  Future<String> getPreviewUrl(
    String fileId, {
    String? customDecryptionPassword,
    Function(double)? onProgress,
  }) async {
    try {
      // Get file info first to check if it's encrypted
      final fileItem = await getFileById(fileId);
      
      // For non-encrypted files, use the preview endpoint with authentication
      if (!fileItem.isEncrypted) {
        final previewUrl = '${AppConstants.baseUrl}${AppConstants.downloadEndpoint}/$fileId/preview';
        final response = await _dioClient.downloadBytes(previewUrl);
        
        // Create blob URL from the authenticated response
        final blob = html.Blob([response.data], fileItem.mimeType);
        return html.Url.createObjectUrl(blob);
      }
      
      // For encrypted files, download and decrypt first
      final fileBytes = await downloadFile(
        fileId,
        customDecryptionPassword: customDecryptionPassword,
        onProgress: onProgress,
      );
      
      // Create blob URL
      final blob = html.Blob([fileBytes], fileItem.mimeType);
      return html.Url.createObjectUrl(blob);
    } catch (e) {
      throw 'Failed to create preview URL: $e';
    }
  }

  /// Checks if file can be decrypted with current encryption settings
  Future<bool> canDecryptFile(String fileId) async {
    try {
      final fileItem = await getFileById(fileId);
      
      if (!fileItem.isEncrypted) {
        return true; // Plaintext files can always be "decrypted"
      }

      // Check if we have encryption password available
      final hasPassword = await KeyManager.getEncryptionPassword() != null;
      return hasPassword;
    } catch (e) {
      return false;
    }
  }

  /// Verifies if the file can be decrypted with a specific password
  Future<bool> verifyDecryptionPassword(String fileId, String password) async {
    try {
      final fileItem = await getFileById(fileId);
      
      if (!fileItem.isEncrypted) {
        return true;
      }

      // Try to download a small portion and decrypt to verify password
      // For now, we'll just check if the password matches the stored one
      return await KeyManager.verifyEncryptionPassword(password);
    } catch (e) {
      return false;
    }
  }

  String _handleError(DioException e) {
    if (e.response != null) {
      final statusCode = e.response!.statusCode;
      final data = e.response!.data;
      
      switch (statusCode) {
        case 400:
          return data['message'] ?? 'Invalid download request';
        case 401:
          return 'Authentication required for download';
        case 403:
          return 'Access denied to file';
        case 404:
          return 'File not found or has been deleted';
        case 500:
          return 'Server error during download';
        default:
          return data['message'] ?? 'Download failed';
      }
    } else if (e.type == DioExceptionType.connectionTimeout) {
      return 'Download timeout. Please check your connection.';
    } else if (e.type == DioExceptionType.receiveTimeout) {
      return 'Download timeout. File may be too large.';
    } else {
      return 'Network error during download. Please try again.';
    }
  }
}