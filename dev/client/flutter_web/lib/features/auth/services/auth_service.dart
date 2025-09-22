import 'package:dio/dio.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/storage/secure_storage.dart';
import '../../../core/constants/app_constants.dart';
import '../models/user_model.dart';

class AuthService {
  final DioClient _dioClient = DioClient.instance;

  Future<AuthResponse> login(LoginRequest request) async {
    try {
      final response = await _dioClient.post(
        '${AppConstants.authEndpoint}/login',
        data: request.toJson(),
      );

      final authResponse = AuthResponse.fromJson(response.data);
      
      await SecureStorage.setToken(authResponse.accessToken);
      await SecureStorage.setRefreshToken(authResponse.refreshToken);
      await SecureStorage.setUserData(authResponse.user.toJson());
      
      return authResponse;
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  Future<AuthResponse> register(RegisterRequest request) async {
    try {
      final response = await _dioClient.post(
        '${AppConstants.authEndpoint}/register',
        data: request.toJson(),
      );

      final authResponse = AuthResponse.fromJson(response.data);
      
      await SecureStorage.setToken(authResponse.accessToken);
      await SecureStorage.setRefreshToken(authResponse.refreshToken);
      await SecureStorage.setUserData(authResponse.user.toJson());
      
      return authResponse;
    } on DioException catch (e) {
      throw _handleError(e);
    }
  }

  Future<void> logout() async {
    try {
      await _dioClient.post('${AppConstants.authEndpoint}/logout');
    } catch (e) {
      // Continue with logout even if server request fails
      // Logout request failed
    } finally {
      await SecureStorage.clearAuthData();
    }
  }

  Future<User?> getCurrentUser() async {
    try {
      final userData = await SecureStorage.getUserData();
      if (userData != null) {
        return User.fromJson(userData);
      }
    } catch (e) {
      // Error getting current user
    }
    return null;
  }

  Future<bool> isLoggedIn() async {
    try {
      final hasToken = await SecureStorage.hasToken();
      if (!hasToken) return false;

      final response = await _dioClient.get('${AppConstants.authEndpoint}/me');
      return response.statusCode == 200;
    } catch (e) {
      await SecureStorage.clearAuthData();
      return false;
    }
  }

  Future<bool> refreshToken() async {
    try {
      final refreshToken = await SecureStorage.getRefreshToken();
      if (refreshToken == null) return false;

      final response = await _dioClient.post(
        '${AppConstants.authEndpoint}/refresh',
        data: {'refreshToken': refreshToken},
      );

      if (response.statusCode == 200) {
        final data = response.data;
        await SecureStorage.setToken(data['accessToken']);
        await SecureStorage.setRefreshToken(data['refreshToken']);
        return true;
      }
    } catch (e) {
      // Token refresh failed
      await SecureStorage.clearAuthData();
    }
    return false;
  }

  String _handleError(DioException e) {
    if (e.response != null) {
      final statusCode = e.response!.statusCode;
      final data = e.response!.data;
      
      switch (statusCode) {
        case 400:
          return data['message'] ?? 'Invalid request';
        case 401:
          return 'Invalid credentials';
        case 409:
          return 'User already exists';
        case 422:
          return 'Validation error';
        case 500:
          return 'Server error. Please try again later.';
        default:
          return data['message'] ?? 'An error occurred';
      }
    } else if (e.type == DioExceptionType.connectionTimeout) {
      return 'Connection timeout. Please check your internet connection.';
    } else if (e.type == DioExceptionType.receiveTimeout) {
      return 'Server response timeout. Please try again.';
    } else {
      return 'Network error. Please check your connection.';
    }
  }
}