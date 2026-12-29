# frozen_string_literal: true

require 'open3'
require 'tmpdir'
require_relative 'spec_helper'

RSpec.describe 'Gradle Wrapper distribution retries' do
  let(:util_script) { File.expand_path('../../lib/util.sh', __dir__) }

  # The first invocation downloads the distribution. Record the properties
  # seen by the Wrapper without starting a daemon or making network requests.
  def write_wrapper(app, properties, exit_code)
    wrapper = File.join(app, 'gradle/wrapper/gradle-wrapper.properties')
    FileUtils.mkdir_p(File.dirname(wrapper))
    File.write(wrapper, properties)
    File.write(File.join(app, 'gradlew'), <<~BASH, perm: 0o755)
      #!/usr/bin/env bash
      [[ "$1" == heroku-start-gradle-daemon ]] || exit 2
      cat gradle/wrapper/gradle-wrapper.properties
      exit #{exit_code}
    BASH
    wrapper
  end

  def start_daemon(properties, retries: nil, exit_code: 0)
    Dir.mktmpdir do |app|
      wrapper = write_wrapper(app, properties, exit_code)
      output, error, status = Open3.capture3(
        { 'GRADLE_WRAPPER_RETRIES' => retries },
        'bash', '-c', 'source "$1"; util::start_gradle_daemon "$2"', 'bash', util_script, app
      )
      expect(status.exitstatus).to eq(exit_code), error
      expect(File.read(wrapper)).to eq(properties)
      output
    end
  end

  it 'enables retries when the Wrapper generated retries=0' do
    output = start_daemon("retries=0\nretryBackOffMs=750\n")
    expect(output.lines.last).to eq("retries=3\n")
    expect(output).to include("retryBackOffMs=750\n")
  end

  it 'enables retries when no value was set and restores the file on failure' do
    expect(start_daemon('networkTimeout=10000', exit_code: 1)).to eq("networkTimeout=10000\nretries=3\n")
  end

  it 'preserves application-specific retry settings' do
    properties = "retries=10\nretryBackOffMs=200\n"
    expect(start_daemon(properties)).to eq(properties)
  end

  it 'leaves the Wrapper configuration alone when opted out' do
    expect(start_daemon('retries=0', retries: 'false')).to eq('retries=0')
  end
end
