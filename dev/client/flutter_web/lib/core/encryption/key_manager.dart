import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../storage/secure_storage.dart';
import 'encryption_service.dart';

class KeyManager {
  static const String _encryptionPasswordKey = 'encryption_password';
  static const String _encryptionEnabledKey = 'encryption_enabled';
  static const FlutterSecureStorage _secureStorage = FlutterSecureStorage();

  /// Sets up encryption for the user with a master password
  static Future<void> setupEncryption(String masterPassword) async {
    try {
      // Store the encryption password securely
      await _secureStorage.write(
        key: _encryptionPasswordKey, 
        value: masterPassword,
      );
      
      // Mark encryption as enabled
      await _secureStorage.write(
        key: _encryptionEnabledKey, 
        value: 'true',
      );
    } catch (e) {
      throw Exception('Failed to setup encryption: $e');
    }
  }

  /// Checks if encryption is enabled for the current user
  static Future<bool> isEncryptionEnabled() async {
    try {
      final enabled = await _secureStorage.read(key: _encryptionEnabledKey);
      return enabled == 'true';
    } catch (e) {
      return false;
    }
  }

  /// Gets the current encryption password
  static Future<String?> getEncryptionPassword() async {
    try {
      if (!await isEncryptionEnabled()) {
        return null;
      }
      return await _secureStorage.read(key: _encryptionPasswordKey);
    } catch (e) {
      return null;
    }
  }

  /// Updates the encryption password
  static Future<void> updateEncryptionPassword(String newPassword) async {
    try {
      await _secureStorage.write(
        key: _encryptionPasswordKey, 
        value: newPassword,
      );
    } catch (e) {
      throw Exception('Failed to update encryption password: $e');
    }
  }

  /// Disables encryption and clears stored keys
  static Future<void> disableEncryption() async {
    try {
      await _secureStorage.delete(key: _encryptionPasswordKey);
      await _secureStorage.delete(key: _encryptionEnabledKey);
    } catch (e) {
      throw Exception('Failed to disable encryption: $e');
    }
  }

  /// Verifies if the provided password is correct
  static Future<bool> verifyEncryptionPassword(String password) async {
    try {
      final storedPassword = await getEncryptionPassword();
      if (storedPassword == null) {
        return false;
      }
      return storedPassword == password;
    } catch (e) {
      return false;
    }
  }

  /// Clears encryption data when user logs out
  static Future<void> clearOnLogout() async {
    try {
      await _secureStorage.delete(key: _encryptionPasswordKey);
      await _secureStorage.delete(key: _encryptionEnabledKey);
    } catch (e) {
      // Ignore errors during cleanup
    }
  }

  /// Derives an encryption password from user's account password
  /// This provides a fallback if user doesn't set a separate encryption password
  static String deriveEncryptionPasswordFromAccount(String email, String accountPassword) {
    // Use a combination of email and password to create encryption key
    // This ensures each user has a unique encryption password even with same account password
    final combined = '$email:$accountPassword:encryption_salt_2024';
    return EncryptionService.hashPassword(combined);
  }

  /// Sets up automatic encryption using account credentials
  static Future<void> setupAutomaticEncryption(String email, String accountPassword) async {
    final encryptionPassword = deriveEncryptionPasswordFromAccount(email, accountPassword);
    await setupEncryption(encryptionPassword);
  }

  /// Gets encryption password derived from account credentials
  static Future<String?> getAccountDerivedEncryptionPassword() async {
    try {
      final userEmail = await SecureStorage.getUserEmail();
      if (userEmail == null) {
        return null;
      }
      
      // For automatic encryption, we need to derive the password
      // In a real implementation, you might want to prompt for account password
      // For now, we'll use the stored encryption password
      return await getEncryptionPassword();
    } catch (e) {
      return null;
    }
  }
}

/// Encryption configuration options
class EncryptionConfig {
  final bool enabled;
  final bool useAccountPassword;
  final bool requirePasswordPrompt;
  
  const EncryptionConfig({
    required this.enabled,
    this.useAccountPassword = true,
    this.requirePasswordPrompt = false,
  });
  
  factory EncryptionConfig.disabled() => const EncryptionConfig(enabled: false);
  
  factory EncryptionConfig.automatic() => const EncryptionConfig(
    enabled: true,
    useAccountPassword: true,
    requirePasswordPrompt: false,
  );
  
  factory EncryptionConfig.manual() => const EncryptionConfig(
    enabled: true,
    useAccountPassword: false,
    requirePasswordPrompt: true,
  );
}