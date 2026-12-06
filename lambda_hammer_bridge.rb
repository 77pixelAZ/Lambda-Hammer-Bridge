# encoding: UTF-8
# Lambda Hammer Bridge — esporta/importa mappe VMF per Hammer (Source Engine).
# Versione migliorata del vecchio plugin Valve "SketchUp to Hammer Export".
# Compatibile con SketchUp 2017 (Ruby 2.2).
require 'sketchup.rb'
require 'extensions.rb'

module Andrea
  module VmfExporter
    unless file_loaded?(__FILE__)
      ext = SketchupExtension.new('Lambda Hammer Bridge', 'lambda_hammer_bridge/main')
      ext.version     = '1.1.0'
      ext.creator     = '77pixelAZ'
      ext.description = 'Ponte tra SketchUp e Hammer (Source Engine): esporta e importa mappe .vmf, ' \
                        'esporta modelli .smd e offre una libreria di materiali ed entità.'
      Sketchup.register_extension(ext, true)
      file_loaded(__FILE__)
    end
  end
end
