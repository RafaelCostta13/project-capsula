class EncryptedObjectRepairJob < EncryptedObjectIntegrityJob
  private

  def work_kind = "repair"
end
