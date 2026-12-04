# frozen_string_literal: true
module Api
    module V1
      class AuthsController < ApiController
        skip_before_action :authenticate_user
        skip_before_action :require_admin_for_writes

        def login
          validate_parameters [:username,:password], params do
            token_command = AuthenticateUserCommand.call(*params.slice(:username, :password).values)
            if token_command.success?
              # Al iniciar sesión se traen del Drive las facturas nuevas, en
              # segundo plano (DriveSyncScheduler).
              DriveSyncScheduler.kick
              send_response({ token: token_command.result }, :ok)
            else
              halt_message( token_command.errors[:base][0] , :unauthorized)

            end
          end
        end
      end
    end
end