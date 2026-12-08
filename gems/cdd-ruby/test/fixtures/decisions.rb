class Decisions
  def check(left, right)
    if left && right
      :both
    end
  end

  def choose(active)
    active ? :yes : :no
  end

  def protected_call
    begin
      risky
    rescue ArgumentError
      recover
    ensure
      cleanup
    end
  end
end
