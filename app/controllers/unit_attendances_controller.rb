class UnitAttendancesController < BaseController
  before_action :set_unit

  def create
    @attendance = @unit.unit_attendances.build(user_id: attendance_params[:user_id], status: :registered)
    authorize @attendance
    if @attendance.save
      redirect_to @unit, notice: t(".created", email: @attendance.user.email)
    else
      redirect_to @unit, alert: @attendance.errors.full_messages.to_sentence
    end
  end

  def update
    @attendance = @unit.unit_attendances.find(params[:id])
    authorize @attendance
    if @attendance.update(attendance_params)
      redirect_to @unit, notice: t(".updated")
    else
      redirect_to @unit, alert: @attendance.errors.full_messages.to_sentence
    end
  end

  def destroy
    @attendance = @unit.unit_attendances.find(params[:id])
    authorize @attendance
    @attendance.destroy
    redirect_to @unit, notice: t(".destroyed")
  end

  # Sets one status for all selected attendances of this unit: all or nothing.
  def bulk_update
    authorize UnitAttendance.new(unit: @unit)
    status = params[:status].presence_in(UnitAttendance.statuses.keys)
    attendances = @unit.unit_attendances.where(id: params[:attendance_ids]).to_a
    return redirect_to(@unit, alert: t(".none_selected")) if status.nil? || attendances.empty?

    UnitAttendance.transaction { attendances.each { |attendance| attendance.update!(status: status) } }
    redirect_to @unit, notice: t(".updated", count: attendances.size)
  rescue ActiveRecord::RecordInvalid => e
    redirect_to @unit, alert: e.record.errors.full_messages.to_sentence
  end

  private

  def set_unit
    @unit = Unit.find(params[:unit_id])
  end

  def attendance_params
    params.require(:unit_attendance).permit(:user_id, :status)
  end
end
