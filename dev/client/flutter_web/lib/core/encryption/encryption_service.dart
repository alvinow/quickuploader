import 'dart:typed_data';
import 'dart:convert';
import 'dart:math';
import 'package:pointycastle/export.dart';
import 'package:convert/convert.dart';

class EncryptionService {
  static const int _keyLength = 32; // 256 bits
  static const int _ivLength = 16; // 128 bits
  static const int _saltLength = 32; // 256 bits
  static const int _pbkdf2Iterations = 100000; // OWASP recommended minimum

  /// Derives an encryption key from a password using PBKDF2
  static Uint8List _deriveKey(String password, Uint8List salt) {
    final pbkdf2 = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64));
    pbkdf2.init(Pbkdf2Parameters(salt, _pbkdf2Iterations, _keyLength));
    
    return pbkdf2.process(Uint8List.fromList(utf8.encode(password)));
  }

  /// Generates a cryptographically secure random byte array
  static Uint8List _generateRandomBytes(int length) {
    final random = Random.secure();
    final bytes = Uint8List(length);
    for (int i = 0; i < length; i++) {
      bytes[i] = random.nextInt(256);
    }
    return bytes;
  }

  /// Encrypts data using AES-256-CBC
  static EncryptedData encrypt(Uint8List data, String password) {
    try {
      // Generate random salt and IV
      final salt = _generateRandomBytes(_saltLength);
      final iv = _generateRandomBytes(_ivLength);
      
      // Derive encryption key from password
      final key = _deriveKey(password, salt);
      
      // Set up AES cipher
      final cipher = PaddedBlockCipher('AES/CBC/PKCS7');
      final params = PaddedBlockCipherParameters(
        ParametersWithIV(KeyParameter(key), iv),
        null,
      );
      
      cipher.init(true, params);
      
      // Encrypt the data
      final encryptedBytes = cipher.process(data);
      
      return EncryptedData(
        encryptedBytes: encryptedBytes,
        salt: salt,
        iv: iv,
      );
    } catch (e) {
      throw EncryptionException('Failed to encrypt data: $e');
    }
  }

  /// Decrypts data using AES-256-CBC
  static Uint8List decrypt(EncryptedData encryptedData, String password) {
    try {
      // Derive decryption key from password and salt
      final key = _deriveKey(password, encryptedData.salt);
      
      // Set up AES cipher for decryption
      final cipher = PaddedBlockCipher('AES/CBC/PKCS7');
      final params = PaddedBlockCipherParameters(
        ParametersWithIV(KeyParameter(key), encryptedData.iv),
        null,
      );
      
      cipher.init(false, params);
      
      // Decrypt the data
      return cipher.process(encryptedData.encryptedBytes);
    } catch (e) {
      throw EncryptionException('Failed to decrypt data: $e');
    }
  }

  /// Encrypts a file and returns the encrypted data with metadata
  static EncryptedFileData encryptFile(Uint8List fileBytes, String password, String originalFileName) {
    try {
      final encryptedData = encrypt(fileBytes, password);
      
      // Create metadata
      final metadata = FileEncryptionMetadata(
        originalFileName: originalFileName,
        originalSize: fileBytes.length,
        encryptedSize: encryptedData.encryptedBytes.length,
        algorithm: 'AES-256-CBC',
        keyDerivation: 'PBKDF2-SHA256',
        iterations: _pbkdf2Iterations,
        encryptedAt: DateTime.now(),
      );
      
      return EncryptedFileData(
        encryptedData: encryptedData,
        metadata: metadata,
      );
    } catch (e) {
      throw EncryptionException('Failed to encrypt file: $e');
    }
  }

  /// Decrypts a file and returns the original data
  static Uint8List decryptFile(EncryptedFileData encryptedFileData, String password) {
    try {
      return decrypt(encryptedFileData.encryptedData, password);
    } catch (e) {
      throw EncryptionException('Failed to decrypt file: $e');
    }
  }

  /// Generates a secure hash of the password for verification
  static String hashPassword(String password) {
    final digest = SHA256Digest();
    final bytes = utf8.encode(password);
    final hash = digest.process(Uint8List.fromList(bytes));
    return hex.encode(hash);
  }

  /// Verifies if a password is correct by comparing hashes
  static bool verifyPassword(String password, String hash) {
    return hashPassword(password) == hash;
  }

  /// Creates an encrypted container with all necessary data for storage
  static EncryptedContainer createEncryptedContainer(
    Uint8List fileBytes, 
    String password, 
    String originalFileName,
  ) {
    final encryptedFileData = encryptFile(fileBytes, password, originalFileName);
    
    // Serialize the container data
    final containerData = {
      'version': '1.0',
      'algorithm': encryptedFileData.metadata.algorithm,
      'keyDerivation': encryptedFileData.metadata.keyDerivation,
      'iterations': encryptedFileData.metadata.iterations,
      'salt': base64.encode(encryptedFileData.encryptedData.salt),
      'iv': base64.encode(encryptedFileData.encryptedData.iv),
      'originalFileName': encryptedFileData.metadata.originalFileName,
      'originalSize': encryptedFileData.metadata.originalSize,
      'encryptedSize': encryptedFileData.metadata.encryptedSize,
      'encryptedAt': encryptedFileData.metadata.encryptedAt.toIso8601String(),
    };
    
    final headerBytes = utf8.encode(json.encode(containerData));
    final headerLength = headerBytes.length;
    
    // Create container: [4 bytes header length][header][encrypted data]
    final container = BytesBuilder();
    container.add(Uint8List.fromList([
      (headerLength >> 24) & 0xFF,
      (headerLength >> 16) & 0xFF,
      (headerLength >> 8) & 0xFF,
      headerLength & 0xFF,
    ]));
    container.add(headerBytes);
    container.add(encryptedFileData.encryptedData.encryptedBytes);
    
    return EncryptedContainer(
      containerBytes: container.toBytes(),
      metadata: encryptedFileData.metadata,
    );
  }

  /// Extracts and decrypts data from an encrypted container
  static Uint8List extractFromEncryptedContainer(
    Uint8List containerBytes, 
    String password,
  ) {
    try {
      if (containerBytes.length < 4) {
        throw EncryptionException('Invalid container: too short');
      }
      
      // Read header length (first 4 bytes)
      final headerLength = (containerBytes[0] << 24) |
          (containerBytes[1] << 16) |
          (containerBytes[2] << 8) |
          containerBytes[3];
      
      if (containerBytes.length < 4 + headerLength) {
        throw EncryptionException('Invalid container: header length mismatch');
      }
      
      // Extract header
      final headerBytes = containerBytes.sublist(4, 4 + headerLength);
      final headerJson = utf8.decode(headerBytes);
      final containerData = json.decode(headerJson) as Map<String, dynamic>;
      
      // Extract encrypted data
      final encryptedBytes = containerBytes.sublist(4 + headerLength);
      
      // Reconstruct encrypted data
      final encryptedData = EncryptedData(
        encryptedBytes: encryptedBytes,
        salt: base64.decode(containerData['salt']),
        iv: base64.decode(containerData['iv']),
      );
      
      // Decrypt and return
      return decrypt(encryptedData, password);
    } catch (e) {
      throw EncryptionException('Failed to extract from encrypted container: $e');
    }
  }

  /// Simple encryption for cache (less secure but faster)
  static Uint8List encryptBytes(Uint8List data, String key) {
    try {
      // Use a simple XOR encryption for cache (not cryptographically secure)
      final keyBytes = utf8.encode(key);
      final keyHash = SHA256Digest().process(Uint8List.fromList(keyBytes));
      
      final encrypted = Uint8List(data.length);
      for (int i = 0; i < data.length; i++) {
        encrypted[i] = data[i] ^ keyHash[i % keyHash.length];
      }
      
      return encrypted;
    } catch (e) {
      throw EncryptionException('Failed to encrypt bytes: $e');
    }
  }

  /// Simple decryption for cache (less secure but faster)
  static Uint8List decryptBytes(Uint8List data, String key) {
    try {
      // XOR decryption is the same as encryption
      return encryptBytes(data, key);
    } catch (e) {
      throw EncryptionException('Failed to decrypt bytes: $e');
    }
  }
}

/// Represents encrypted data with salt and IV
class EncryptedData {
  final Uint8List encryptedBytes;
  final Uint8List salt;
  final Uint8List iv;

  const EncryptedData({
    required this.encryptedBytes,
    required this.salt,
    required this.iv,
  });
}

/// Represents metadata about encrypted file
class FileEncryptionMetadata {
  final String originalFileName;
  final int originalSize;
  final int encryptedSize;
  final String algorithm;
  final String keyDerivation;
  final int iterations;
  final DateTime encryptedAt;

  const FileEncryptionMetadata({
    required this.originalFileName,
    required this.originalSize,
    required this.encryptedSize,
    required this.algorithm,
    required this.keyDerivation,
    required this.iterations,
    required this.encryptedAt,
  });

  Map<String, dynamic> toJson() => {
    'originalFileName': originalFileName,
    'originalSize': originalSize,
    'encryptedSize': encryptedSize,
    'algorithm': algorithm,
    'keyDerivation': keyDerivation,
    'iterations': iterations,
    'encryptedAt': encryptedAt.toIso8601String(),
  };

  factory FileEncryptionMetadata.fromJson(Map<String, dynamic> json) => 
    FileEncryptionMetadata(
      originalFileName: json['originalFileName'],
      originalSize: json['originalSize'],
      encryptedSize: json['encryptedSize'],
      algorithm: json['algorithm'],
      keyDerivation: json['keyDerivation'],
      iterations: json['iterations'],
      encryptedAt: DateTime.parse(json['encryptedAt']),
    );
}

/// Represents encrypted file data with metadata
class EncryptedFileData {
  final EncryptedData encryptedData;
  final FileEncryptionMetadata metadata;

  const EncryptedFileData({
    required this.encryptedData,
    required this.metadata,
  });
}

/// Represents a complete encrypted container for storage
class EncryptedContainer {
  final Uint8List containerBytes;
  final FileEncryptionMetadata metadata;

  const EncryptedContainer({
    required this.containerBytes,
    required this.metadata,
  });
}

/// Custom exception for encryption-related errors
class EncryptionException implements Exception {
  final String message;
  
  const EncryptionException(this.message);
  
  @override
  String toString() => 'EncryptionException: $message';
}