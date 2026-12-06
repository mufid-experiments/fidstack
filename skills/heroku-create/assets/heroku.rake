namespace :heroku do
  desc "Deploy the committed HEAD to Heroku through the Build API, for repositories that git push cannot deploy"
  task :deploy, [ :app, :ref ] do |_task, args|
    ruby "script/heroku_deploy.rb", *{ "--app" => args[:app], "--ref" => args[:ref] }.compact.flatten
  end
end
