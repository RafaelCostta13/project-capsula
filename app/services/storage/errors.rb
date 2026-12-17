module Storage
  module Errors
    class Error < StandardError; end
    class ConfigurationError < Error; end
    class InvalidInputError < Error; end
    class AuthenticationError < Error; end
    class AccessDeniedError < Error; end
    class ObjectAlreadyExistsError < Error; end
    class ObjectNotFoundError < Error; end
    class BucketUnavailableError < Error; end
    class BucketNotFoundError < BucketUnavailableError; end
    class BucketConflictError < BucketUnavailableError; end
    class ConnectionError < Error; end
    class TimeoutError < Error; end
    class StorageUnavailableError < Error; end
    class IncompleteReadError < Error; end
    class SizeLimitError < Error; end
    class OperationOutcomeUnknownError < Error; end
    class UnexpectedStorageError < Error; end
  end
end
