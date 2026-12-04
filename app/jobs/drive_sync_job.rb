# Lectura del Drive al iniciar sesión (DriveSyncScheduler.kick). Corre con el
# adaptador por defecto de Rails (:async), en un hilo del mismo proceso: si el
# proceso se reinicia en el medio, la lectura se pierde y la próxima la cubre.
class DriveSyncJob < ApplicationJob
  def perform
    DriveSyncScheduler.run_if_older_than(DriveSyncScheduler::LOGIN_MIN_AGE, reason: 'inicio de sesión')
  end
end
