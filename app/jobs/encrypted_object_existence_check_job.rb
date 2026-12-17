class EncryptedObjectExistenceCheckJob < EncryptedObjectIntegrityJob
  private

  def work_kind = "existence"
end
