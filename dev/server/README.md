# QuickUploader Server

A secure and fast file upload/download server built with NestJS, TypeScript, and MongoDB.

## Features

- **Authentication**: JWT-based authentication with refresh tokens
- **File Upload**: Secure file upload with validation and checksum verification
- **File Download**: Direct download and streaming support for large files
- **Security**: Rate limiting, file type validation, and user-based access control
- **Database**: MongoDB with Mongoose ODM
- **TypeScript**: Full TypeScript support for type safety

## Prerequisites

- Node.js (v16 or higher)
- MongoDB (running locally or connection string)
- npm or yarn

## Installation

1. Install dependencies:
```bash
npm install
```

2. Configure environment variables:
Copy `.env` file and update the values according to your setup:
```bash
# Database
MONGODB_URI=mongodb://localhost:27017/quickuploader

# JWT
JWT_SECRET=your-secret-key-here
JWT_EXPIRE_TIME=24h

# Server
PORT=3000
```

3. Start the server:
```bash
# Development
npm run start:dev

# Production
npm run build
npm run start:prod
```

## API Endpoints

### Authentication
- `POST /api/auth/register` - Register new user
- `POST /api/auth/login` - Login user

### File Upload
- `POST /api/upload` - Upload a file
- `GET /api/upload` - Get user's files
- `GET /api/upload/:id` - Get file details
- `DELETE /api/upload/:id` - Delete file

### File Download
- `GET /api/download/:id` - Download file
- `GET /api/download/:id/stream` - Stream file (with range support)
- `GET /api/download/:id/info` - Get file information

## Usage Examples

### Register User
```bash
curl -X POST http://localhost:3000/api/auth/register \
  -H "Content-Type: application/json" \
  -d '{"email": "user@example.com", "password": "password123"}'
```

### Upload File
```bash
curl -X POST http://localhost:3000/api/upload \
  -H "Authorization: Bearer YOUR_JWT_TOKEN" \
  -F "file=@/path/to/your/file.pdf"
```

### Download File
```bash
curl -X GET http://localhost:3000/api/download/FILE_ID \
  -H "Authorization: Bearer YOUR_JWT_TOKEN" \
  --output downloaded_file.pdf
```

## Security Features

- File type validation
- File size limits
- User-based file access control
- Rate limiting (100 requests per minute)
- JWT authentication
- Input validation and sanitization

## Development

```bash
# Start in development mode
npm run start:dev

# Build for production
npm run build

# Run tests
npm run test
```

## Project Structure

```
src/
├── auth/              # Authentication module
├── upload/            # File upload module
├── download/          # File download module
├── schemas/           # MongoDB schemas
├── config/            # Configuration
├── common/            # Shared utilities
└── main.ts            # Application entry point
```