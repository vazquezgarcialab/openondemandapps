#!/usr/bin/env ruby
# Checks every app in this repo without a cluster or an OnDemand portal:
# renders the forms, submit files and scripts, then checks the result.
#
#   module load Ruby/3.4.2-GCCcore-13.3.0      # on Nucleus
#   ruby .github/check_apps.rb [OUTPUT_DIR]
#
# With OUTPUT_DIR, the rendered shell scripts are kept there (for ShellCheck).
# (Kept in .github because OnDemand would list a visible folder here as an app.)
#
# An app is any top-level folder with a manifest.yml. Test values come from each
# app's own form, so a new app is covered without changing this file.
require "erb"
require "fileutils"
require "open3"
require "ostruct"
require "pathname"
require "shellwords"
require "tmpdir"
require "yaml"

# Partition limits, from `scontrol -a show partition`. Update when MGB changes them.
PARTITIONS = {
  "interactive" => { hours: 12 },
  "normal"      => { hours: 24 },
  "bigmem"      => { hours: 48 },
  "long"        => { hours: 168 },
  "short"       => { hours: 3 },
  "gpu-l40s"    => { hours: 8,  gpus: 2 },
  "gpu-h200"    => { hours: 12, gpus: 8 },
}.freeze
DEFAULT_PARTITION = "interactive"

# OnDemand runs on Rails, which adds these.
class Object
  def blank? = respond_to?(:empty?) ? !!empty? : !self
  def present? = !blank?
end
class String
  def blank? = strip.empty?
end

# Gives a template the values it may use; anything else is an error, so a
# misspelled or missing form field is caught.
class Values
  def initialize(values) = @values = values.transform_keys(&:to_s)
  def respond_to_missing?(name, _private = false) = @values.key?(name.to_s)
  def template_binding = binding

  def method_missing(name, *args)
    return @values[name.to_s] if @values.key?(name.to_s)
    raise NameError, "template uses `#{name}`, which the form does not define"
  end
end

def render(file, values = {})
  text = File.read(file)
  return text unless file.end_with?(".erb")
  erb = ERB.new(text, trim_mode: "-")
  erb.filename = file
  erb.result(Values.new(values).template_binding)
end

$failures = 0
def check(app, description, ok, detail = nil)
  return if ok
  $failures += 1
  puts "FAIL  #{app}: #{description}#{" (#{detail})" if detail}"
end

# Runs a block, reporting an exception as a failed check.
def attempt(app, description)
  yield
rescue StandardError, SyntaxError => e
  check(app, description, false, e.message.lines.first(3).join(" ").strip)
  nil
end

def option_value(option) = option.is_a?(Array) ? option[1].to_s : option.to_s

# What the form submits if the user changes nothing.
def form_defaults(form)
  form["form"].to_h do |name|
    attribute = form.dig("attributes", name)
    value = attribute.is_a?(Hash) ? attribute["value"] : attribute
    if value.nil? && attribute.is_a?(Hash) && attribute["options"]
      value = option_value(attribute["options"].first)
    end
    [name, value.to_s]
  end.merge(
    (form["attributes"] || {}).reject { |k, v| form["form"].include?(k) || v.is_a?(Hash) }
                              .transform_values(&:to_s)
  )
end

# Reads a Slurm option from the submit arguments.
def slurm(args, *names)
  i = args.index { |a| names.include?(a) }
  i && args[i + 1]
end

def slurm_hours(time)
  days, clock = time.include?("-") ? time.split("-", 2) : ["0", time]
  days.to_i * 24 + clock.split(":").first.to_i
end

def check_files(app, readme)
  %w[manifest.yml icon.png README.md submit.yml.erb template/script.sh.erb].each do |f|
    check(app, "#{f} is missing", File.file?("#{app}/#{f}"))
  end
  check(app, "not in the apps table of the main README", readme.match?(/^\| `#{Regexp.escape(app)}` \|/))
  if File.file?("#{app}/template/script.sh.erb")
    check(app, "template/script.sh.erb is not executable (chmod 755), so sessions fail with 'Permission denied'",
          File.executable?("#{app}/template/script.sh.erb"))
  end
  attempt(app, "manifest.yml is valid") do
    manifest = YAML.safe_load(File.read("#{app}/manifest.yml"))
    %w[name category subcategory role description].each do |key|
      check(app, "manifest.yml has no #{key}", manifest[key].to_s.present?)
    end
    check(app, "manifest.yml role is not batch_connect", manifest["role"] == "batch_connect")
  end
end

def check_form(app, form)
  check(app, "form cluster is not nucleus", form["cluster"] == "nucleus", form["cluster"])
  form["form"].each do |name|
    next if name.start_with?("bc_") # provided by OnDemand
    check(app, "form lists `#{name}` but does not define it", form["attributes"].key?(name))
  end

  options = form.dig("attributes", "queue", "options") || []
  check(app, "default partition is not #{DEFAULT_PARTITION}",
        option_value(options.first) == DEFAULT_PARTITION, option_value(options.first))
  options.each do |option|
    name = option_value(option)
    limit = PARTITIONS[name]
    check(app, "form offers an unknown partition", !limit.nil?, name)
    next unless limit && option.is_a?(Array)
    data = option.grep(Hash).reduce({}, :merge)
    { "data-max-num-hours" => limit[:hours], "data-max-num-gpus" => limit[:gpus] }.each do |key, max|
      check(app, "#{name} has the wrong #{key}", data[key] == max, "#{data[key]}, limit #{max}") if data.key?(key)
    end
  end
  options.map { |o| option_value(o) }
end

def submit_args(app, values)
  submit = YAML.safe_load(render("#{app}/submit.yml.erb", values), aliases: true)
  [submit, submit.dig("script", "native").map(&:to_s)]
end

def check_submit(app, defaults, offered)
  submit, args = submit_args(app, defaults)
  check(app, "submit.yml.erb has no batch_connect template", submit.dig("batch_connect", "template").to_s.present?)
  hours = slurm_hours(slurm(args, "--time", "-t"))
  check(app, "default session is longer than the default partition allows",
        hours <= PARTITIONS[DEFAULT_PARTITION][:hours], "#{hours} h")

  has_gpu_field = defaults.key?("num_gpus")
  PARTITIONS.each do |name, limit|
    next unless offered.include?(name) || (limit[:gpus] && has_gpu_field)
    # Include values the form should have prevented: its limits are applied by
    # JavaScript in the browser, so the submit file must not rely on them.
    ["0", "1", "99"].each do |requested|
      job, args = submit_args(app, defaults.merge("queue" => name, "num_gpus" => requested, "num_hours" => "999"))
      partition = slurm(args, "--partition", "-p") || job.dig("script", "queue_name")
      label = "#{name} with #{requested} GPUs requested"
      check(app, "#{label}: wrong partition", partition == name, partition.inspect)
      gpus = slurm(args, "--gpus")
      if limit[:gpus]
        want = requested.to_i.clamp(1, limit[:gpus]).to_s
        check(app, "#{label}: should ask Slurm for #{want}", gpus == want, gpus.inspect)
        got = slurm_hours(slurm(args, "--time", "-t"))
        check(app, "#{label}: exceeds the #{limit[:hours]} h limit", got <= limit[:hours], "#{got} h")
      else
        check(app, "#{label}: must not ask for GPUs", gpus.nil?, gpus)
      end
    end
  end
  submit
end

def check_scripts(app, defaults, submit, out)
  # Once as submitted untouched, once with every empty field filled in, so that
  # both sides of the templates' `if blank?` branches are checked.
  filled = defaults.transform_values { |v| v.blank? ? "test" : v }
  { "defaults" => defaults, "filled" => filled }.each do |set, values|
    session = OpenStruct.new(staged_root: Pathname.new("/staged"))
    scripts = Dir.glob("#{app}/template/*.{sh,sh.erb}").sort.to_h do |file|
      text = attempt(app, "#{file} renders") { render(file, "context" => Values.new(values), "session" => session) }
      [File.basename(file, ".erb"), text]
    end
    wrapper = attempt(app, "submit.yml.erb renders with #{set}") { submit_args(app, values).first.dig("batch_connect", "script_wrapper") }
    scripts["script_wrapper.sh"] = "#!/bin/bash\n#{wrapper.gsub("%s", ":")}" if wrapper

    scripts.compact.each do |name, text|
      path = "#{out}/#{app}/#{set}/#{name}"
      FileUtils.mkdir_p(File.dirname(path))
      # OnDemand sources before.sh and after.sh from bash; they have no #! line.
      File.write(path, text.start_with?("#!") ? text : "#!/bin/bash\n#{text}")
      message, status = Open3.capture2e("bash", "-n", path)
      check(app, "#{name} is not valid bash (#{set})", status.success?, message.lines.first.to_s.strip)
    end
  end

  view = "#{app}/view.html.erb"
  return unless File.file?(view)
  given = %w[host port password] + (submit.dig("batch_connect", "conn_params") || []).map(&:to_s)
  attempt(app, "view.html.erb renders") { render(view, given.to_h { |k| [k, "x"] }) }
end

Dir.chdir(File.expand_path("..", __dir__)) do
  apps = Dir.glob("*/manifest.yml").map { |f| File.dirname(f) }.sort
  abort "No apps found" if apps.empty?
  out = ARGV[0] ? File.expand_path(ARGV[0], ENV["PWD"]) : Dir.mktmpdir
  readme = File.read("README.md")

  apps.each do |app|
    before = $failures
    check_files(app, readme)
    form_file = ["#{app}/form.yml.erb", "#{app}/form.yml"].find { |f| File.file?(f) }
    check(app, "no form.yml or form.yml.erb", !form_file.nil?)
    form = form_file && attempt(app, "#{form_file} is valid") { YAML.safe_load(render(form_file), aliases: true) }
    if form
      attempt(app, "form, submit file and scripts can be checked") do
        offered = check_form(app, form)
        defaults = form_defaults(form)
        submit = check_submit(app, defaults, offered)
        check_scripts(app, defaults, submit, out)
      end
    end
    puts "ok    #{app}" if $failures == before
  end

  FileUtils.rm_rf(out) unless ARGV[0]
  puts "\n#{apps.size} apps, #{$failures.zero? ? "all checks passed" : "#{$failures} checks failed"}"
end
exit($failures.zero? ? 0 : 1)
