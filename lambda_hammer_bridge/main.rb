# encoding: UTF-8
require 'sketchup.rb'

dir = File.dirname(__FILE__)
require File.join(dir, 'lang.rb')
require File.join(dir, 'geometry.rb')
require File.join(dir, 'vmf_writer.rb')
require File.join(dir, 'collector.rb')
require File.join(dir, 'vmf_parser.rb')
require File.join(dir, 'importer.rb')
require File.join(dir, 'smd_writer.rb')
require File.join(dir, 'smd_exporter.rb')
require File.join(dir, 'source_fs.rb')
require File.join(dir, 'fgd.rb')
require File.join(dir, 'library_data.rb')
require File.join(dir, 'library.rb')
require File.join(dir, 'sample_map.rb')
require File.join(dir, 'tests.rb')

module Andrea
  module VmfExporter
    PREFS = 'Andrea_VmfExporter'.freeze

    def self.options
      {
        :scale            => Sketchup.read_default(PREFS, 'scale', 1.0).to_f,
        :default_material => Sketchup.read_default(PREFS, 'default_material', 'DEV/DEV_MEASUREGENERIC01B'),
        :skyname          => Sketchup.read_default(PREFS, 'skyname', 'sky_day01_01'),
        :include_hidden   => Sketchup.read_default(PREFS, 'include_hidden', false) ? true : false
      }
    end

    def self.save_options(o)
      Sketchup.write_default(PREFS, 'scale', o[:scale])
      Sketchup.write_default(PREFS, 'default_material', o[:default_material])
      Sketchup.write_default(PREFS, 'skyname', o[:skyname])
      Sketchup.write_default(PREFS, 'include_hidden', o[:include_hidden])
    end

    # Restituisce le opzioni scelte, oppure nil se l'utente annulla.
    def self.ask_options(selection_available)
      o = options
      imported_sky = Sketchup.active_model.get_attribute(ATTR_DICT, 'skyname')
      o[:skyname] = imported_sky if imported_sky && !imported_sky.to_s.empty?
      prompts = [tr('Scala (unità Hammer per pollice)', 'Scale (Hammer units per inch)'),
                 tr('Materiale per facce senza materiale', 'Material for faces without a material'),
                 tr('Skybox (se non c\'è un oggetto SKY.)', 'Skybox (if there is no SKY. object)'),
                 tr('Includi oggetti nascosti', 'Include hidden objects')]
      defaults = [o[:scale].to_s, o[:default_material], o[:skyname], o[:include_hidden] ? yes : no]
      lists = ['', '', '', "#{yes}|#{no}"]
      sel_only = tr('Solo la selezione', 'Selection only')
      if selection_available
        prompts << tr('Esporta', 'Export')
        defaults << sel_only
        lists << "#{sel_only}|#{tr('Tutto il modello', 'Whole model')}"
      end
      res = UI.inputbox(prompts, defaults, lists, tr('Esporta VMF per Hammer', 'Export VMF for Hammer'))
      return nil unless res

      scale = res[0].to_s.tr(',', '.').to_f
      if scale <= 0
        UI.messagebox(scale_error)
        return nil
      end
      o[:scale] = scale
      o[:default_material] = res[1].to_s.strip.empty? ? 'DEV/DEV_MEASUREGENERIC01B' : res[1].to_s.strip
      o[:skyname] = res[2].to_s.strip.empty? ? 'sky_day01_01' : res[2].to_s.strip
      o[:include_hidden] = (res[3] == yes)
      save_options(o)
      o[:selection_only] = selection_available && res[4] == sel_only
      o
    end

    def self.scale_error
      tr('La scala deve essere un numero maggiore di zero.', 'The scale must be a number greater than zero.')
    end

    def self.collect(model, opts)
      ents = opts[:selection_only] ? model.selection.to_a : model.entities.to_a
      Collector.new(model, opts).run(ents)
    end

    def self.select_problems(model, problems)
      return if problems.empty?
      model.selection.clear
      problems.each do |p|
        begin
          model.selection.add(p) if p.valid?
        rescue StandardError
          nil
        end
      end
    end

    def self.report_text(c, limit = 12)
      s = c.stats
      text = tr("Brush esportati: #{s[:brushes]}\n" \
                "Entità esportate: #{s[:entities]}\n" \
                "Facce con orientamento corretto in automatico: #{s[:flipped]}\n" \
                "Oggetti scartati: #{s[:skipped]}\n",
                "Brushes exported: #{s[:brushes]}\n" \
                "Entities exported: #{s[:entities]}\n" \
                "Faces automatically re-oriented: #{s[:flipped]}\n" \
                "Objects skipped: #{s[:skipped]}\n")
      unless c.warnings.empty?
        text << tr("\nAvvisi:\n", "\nWarnings:\n")
        c.warnings.first(limit).each { |w| text << "• #{w}\n" }
        if c.warnings.size > limit
          text << tr("… e altri #{c.warnings.size - limit} (vedi Ruby Console).\n",
                     "… and #{c.warnings.size - limit} more (see the Ruby Console).\n")
        end
        c.warnings.each { |w| puts "[VMF] #{w}" }
      end
      text
    end

    def self.export
      model = Sketchup.active_model
      opts = ask_options(!model.selection.empty?)
      return unless opts

      base = model.title.to_s.empty? ? tr('mappa', 'map') : model.title.to_s
      dir = model.path.to_s.empty? ? nil : File.dirname(model.path)
      path = UI.savepanel(tr('Salva file VMF', 'Save VMF file'), dir, "#{base}.vmf")
      return unless path
      path += '.vmf' unless path =~ /\.vmf\z/i

      c = collect(model, opts)
      if c.stats[:brushes] == 0
        UI.messagebox(tr("Nessun brush valido da esportare.\n\n", "No valid brushes to export.\n\n") + report_text(c))
        select_problems(model, c.problems)
        return
      end

      text = VmfWriter.new.write(c.map)
      File.open(path, 'wb') { |f| f.write(text.gsub("\n", "\r\n")) }

      msg = tr("File salvato:\n#{path}\n\n", "File saved:\n#{path}\n\n") + report_text(c)
      if c.problems.empty?
        UI.messagebox(msg)
      else
        msg << tr("\nVuoi selezionare gli oggetti che hanno problemi?", "\nDo you want to select the objects with problems?")
        select_problems(model, c.problems) if UI.messagebox(msg, MB_YESNO) == IDYES
      end
    rescue StandardError => e
      UI.messagebox(tr("Errore durante l'esportazione:\n", "Error during export:\n") + e.message)
      puts e.backtrace.join("\n")
    end

    def self.check
      model = Sketchup.active_model
      opts = options
      opts[:selection_only] = !model.selection.empty?
      c = collect(model, opts)
      where = opts[:selection_only] ? tr('nella selezione', 'in the selection') : tr('nel modello', 'in the model')
      if c.problems.empty?
        UI.messagebox(tr("Tutto a posto #{where}.\n\n", "Everything is fine #{where}.\n\n") + report_text(c))
      else
        select_problems(model, c.problems)
        UI.messagebox(tr("Ho trovato problemi #{where}; gli oggetti coinvolti sono stati selezionati.\n\n",
                         "I found problems #{where}; the objects involved have been selected.\n\n") +
                      report_text(c))
      end
    end

    def self.edit_entity
      model = Sketchup.active_model
      sel = model.selection.to_a.select { |e| e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance) }
      if sel.empty?
        UI.messagebox(tr('Seleziona uno o più gruppi o componenti.', 'Select one or more groups or components.'))
        return
      end
      first = sel.first
      # classe e proprietà effettive (anche quelle predefinite della libreria o del nome ENT.)
      cls, kvh = VmfExporter.entity_settings(first)
      cls ||= ''
      kv = kvh.map { |k, v| "#{k}=#{v}" }.join('; ')
      type = first.get_attribute(ATTR_DICT, 'type', 'auto')
      res = UI.inputbox([tr('Classe (vuoto = nessuna entità)', 'Class (empty = no entity)'),
                         tr('Proprietà (chiave=valore; chiave=valore)', 'Properties (key=value; key=value)'),
                         tr('Tipo', 'Type')],
                        [cls, kv, type], ['', '', 'auto|point|brush'],
                        tr("Entità Hammer (#{sel.size} oggetti)", "Hammer entity (#{sel.size} objects)"))
      return unless res

      model.start_operation(tr('Imposta entità Hammer', 'Set Hammer entity'), true)
      sel.each do |e|
        if res[0].to_s.strip.empty?
          e.attribute_dictionaries.delete(ATTR_DICT) if e.attribute_dictionaries
        else
          e.set_attribute(ATTR_DICT, 'classname', res[0].to_s.strip)
          e.set_attribute(ATTR_DICT, 'keyvalues', res[1].to_s.strip)
          e.delete_attribute(ATTR_DICT, 'kv_pairs') # il testo modificato sostituisce l'elenco importato
          if res[2] == 'auto'
            e.delete_attribute(ATTR_DICT, 'type')
          else
            e.set_attribute(ATTR_DICT, 'type', res[2])
          end
        end
      end
      model.commit_operation
    end

    def self.import
      model = Sketchup.active_model
      path = UI.openpanel(tr('Apri file VMF', 'Open VMF file'), nil, tr('Mappe Hammer', 'Hammer maps') + '|*.vmf||')
      return unless path

      o = options
      tex_dir = Sketchup.read_default(PREFS, 'texture_dir', '')
      game_label = if Library.game_dir.empty?
                     tr('nessun gioco impostato nella Libreria', 'no game set in the Library')
                   else
                     File.basename(Library.game_dir)
                   end
      res = UI.inputbox([tr('Scala (unità Hammer per pollice)', 'Scale (Hammer units per inch)'),
                         tr('Cartella texture (facoltativa, immagini PNG/TGA/JPG con i percorsi dei materiali)',
                            'Texture folder (optional, PNG/TGA/JPG images named by material path)'),
                         tr("Texture dal gioco (#{game_label})", "Textures from the game (#{game_label})")],
                        [o[:scale].to_s, tex_dir, Library.game_dir.empty? ? no : yes],
                        ['', '', "#{yes}|#{no}"], tr('Importa VMF da Hammer', 'Import VMF from Hammer'))
      return unless res
      scale = res[0].to_s.tr(',', '.').to_f
      if scale <= 0
        UI.messagebox(scale_error)
        return
      end
      Sketchup.write_default(PREFS, 'texture_dir', res[1].to_s.strip)

      game = res[2] == yes ? (Library.game rescue nil) : nil
      imp = Importer.new(model, :scale => scale, :texture_dir => res[1].to_s.strip.tr('\\', '/'), :game => game)
      model.start_operation(tr('Importa VMF', 'Import VMF'), true)
      begin
        imp.run(path)
        model.commit_operation
      rescue StandardError => e
        model.abort_operation
        UI.messagebox(tr("Errore durante l'importazione:\n", "Error during import:\n") + e.message)
        puts e.backtrace.join("\n")
        return
      end

      s = imp.stats
      msg = tr("Importazione completata.\n\n" \
               "Brush: #{s[:solids]}\nEntità: #{s[:entities]}\n" \
               "Materiali creati: #{s[:materials]} (con texture: #{s[:textures]})\n" \
               "Brush non ricostruiti: #{s[:failed]}\n",
               "Import complete.\n\n" \
               "Brushes: #{s[:solids]}\nEntities: #{s[:entities]}\n" \
               "Materials created: #{s[:materials]} (with texture: #{s[:textures]})\n" \
               "Brushes not rebuilt: #{s[:failed]}\n")
      unless imp.warnings.empty?
        msg << tr("\nAvvisi:\n", "\nWarnings:\n") + imp.warnings.first(10).map { |w| "• #{w}" }.join("\n")
        imp.warnings.each { |w| puts "[VMF import] #{w}" }
      end
      model.active_view.zoom_extents
      UI.messagebox(msg)
    end

    # ---------------- Export SMD ----------------

    def self.container?(e)
      e.is_a?(Sketchup::Group) || e.is_a?(Sketchup::ComponentInstance)
    end

    def self.clean_path(s)
      s.to_s.tr('\\', '/').split('/').map { |seg| seg.downcase.gsub(/[^a-z0-9_\-]+/, '_') }
       .reject(&:empty?).join('/')
    end

    # Nome predefinito: oggetto chiamato "SMD_nome" o "nome_SMD" (anche con percorso,
    # es. "\props_highway\bridge_smd"), altrimenti il nome del file.
    def self.smd_default_modelname(model, sel)
      if sel.size == 1 && container?(sel[0])
        e = sel[0]
        [e.name.to_s, (e.respond_to?(:definition) ? e.definition.name.to_s : '')].each do |raw|
          n = raw.strip.sub(/#\d+\z/, '')
          base = n.tr('\\', '/').split('/').last.to_s
          next unless base =~ /\ASMD_.+/i || base =~ /.+_SMD\z/i
          n = n.sub(/SMD_(?=[^\/\\]*\z)/i, '').sub(/_SMD\z/i, '')
          path = clean_path(n)
          return path.include?('/') ? path : "sketchup/#{path}" unless path.empty?
        end
        n = clean_path(e.name.to_s.empty? && e.respond_to?(:definition) ? e.definition.name : e.name)
        return "sketchup/#{n}" unless n.empty?
      end
      t = clean_path(model.title)
      "sketchup/#{t.empty? ? 'modello' : t}"
    end

    # Scrive SMD (+ collisione, QC, VMT, texture). Restituisce un hash con il resoconto.
    # o: :entities, :modelname, :scale, :origin_object, :collision (:phys|:box|:none),
    #    :static, :extras, :dir
    def self.write_smd_package(model, o)
      require 'fileutils'
      ents = o[:entities]
      base = Geom::Transformation.scaling(o[:scale].to_f)
      if o[:origin_object] && ents.size == 1 && container?(ents[0])
        base = base * ents[0].transformation.inverse
      end
      c = SmdCollector.new(model, :include_hidden => false).run(ents, base)
      raise tr('Non ci sono facce visibili da esportare.', 'There are no visible faces to export.') if c.reference.empty?

      modelname = clean_path(o[:modelname])
      modelname = 'sketchup/modello' if modelname.empty?
      name = modelname.split('/').last
      dir = o[:dir]
      FileUtils.mkdir_p(dir)
      warnings = c.warnings.dup
      files = []

      smd_path = File.join(dir, "#{name}.smd")
      File.open(smd_path, 'wb') { |f| f.write(SmdWriter.smd(c.reference)) }
      files << smd_path

      hulls = []
      case o[:collision]
      when :phys
        hulls = c.hulls
        if hulls.empty?
          warnings << tr('Nessun oggetto "PHYS" trovato: come collisione uso la scatola di ingombro.',
                         'No "PHYS" object found: the bounding box is used as collision.')
          b = c.bounds
          hulls = [SmdWriter.box_triangles(b[0], b[1])]
        end
      when :box
        b = c.bounds
        hulls = [SmdWriter.box_triangles(b[0], b[1])]
      end
      if hulls.size > 20
        warnings << tr("#{hulls.size} parti di collisione: Valve consiglia di restare sotto le 20.",
                       "#{hulls.size} collision parts: Valve recommends staying below 20.")
      end
      unless hulls.empty?
        phys_path = File.join(dir, "#{name}_phys.smd")
        File.open(phys_path, 'wb') { |f| f.write(SmdWriter.smd(hulls.flatten(1))) }
        files << phys_path
      end

      textures = 0
      if o[:extras]
        qc_path = File.join(dir, "#{name}.qc")
        File.open(qc_path, 'wb') do |f|
          f.write(SmdWriter.qc(:modelname => modelname, :name => name, :static => o[:static],
                               :collision => !hulls.empty?, :concave => hulls.size > 1))
        end
        files << qc_path

        mat_dir = File.join(dir, 'materials', 'models', *modelname.split('/'))
        FileUtils.mkdir_p(mat_dir)
        tw = Sketchup.create_texture_writer
        c.materials.each do |mname, mat|
          File.open(File.join(mat_dir, "#{mname}.vmt"), 'wb') { |f| f.write(SmdWriter.vmt(modelname, mname)) }
          next unless mat && mat.texture
          ent, side = c.material_entities[mname]
          next unless ent
          png = File.join(mat_dir, "#{mname}.png")
          ok = if ent.is_a?(Sketchup::Face)
                 tw.load(ent, side)
                 tw.write(ent, side, png)
               else
                 tw.load(ent)
                 tw.write(ent, png)
               end
          textures += 1 if ok == 0 && File.exist?(png)
        end
        files << mat_dir
      end

      { :files => files, :triangles => c.reference.size, :materials => c.materials.keys,
        :hulls => hulls.size, :textures => textures, :warnings => warnings, :modelname => modelname }
    end

    def self.export_smd
      model = Sketchup.active_model
      sel = model.selection.to_a.select { |e| container?(e) || e.is_a?(Sketchup::Face) }
      ents = sel.empty? ? model.entities.to_a : sel
      single = sel.size == 1 && container?(sel[0])

      o = options
      c_sel = tr('Oggetto selezionato', 'Selected object')
      c_origin = tr('Origine del modello', 'Model origin')
      c_phys = tr('Oggetti PHYS', 'PHYS objects')
      c_box = tr('Scatola di ingombro', 'Bounding box')
      c_static = tr('Prop statico', 'Static prop')
      c_extras = tr('QC, VMT e texture', 'QC, VMT and textures')
      prompts = [tr('Nome modello (percorso in models/, senza .mdl)', 'Model name (path in models/, without .mdl)'),
                 tr('Scala (unità Hammer per pollice)', 'Scale (Hammer units per inch)'),
                 tr('Origine', 'Origin'), tr('Collisione', 'Collision'), tr('Tipo', 'Type'),
                 tr('File aggiuntivi', 'Extra files')]
      defaults = [smd_default_modelname(model, sel), o[:scale].to_s,
                  single ? c_sel : c_origin, c_phys, c_static, c_extras]
      lists = ['', '', single ? "#{c_sel}|#{c_origin}" : c_origin,
               "#{c_phys}|#{c_box}|#{tr('Nessuna', 'None')}",
               "#{c_static}|#{tr('Prop fisico', 'Physics prop')}",
               "#{c_extras}|#{tr('Solo SMD', 'SMD only')}"]
      title = if sel.empty?
                tr('Esporta SMD (tutto il modello)', 'Export SMD (whole model)')
              else
                tr("Esporta SMD (#{sel.size} oggetti selezionati)", "Export SMD (#{sel.size} selected objects)")
              end
      res = UI.inputbox(prompts, defaults, lists, title)
      return unless res
      scale = res[1].to_s.tr(',', '.').to_f
      if scale <= 0
        UI.messagebox(scale_error)
        return
      end

      last_dir = Sketchup.read_default(PREFS, 'smd_dir', '')
      dir = UI.select_directory(:title => tr('Cartella in cui salvare i file del modello',
                                             'Folder where the model files will be saved'),
                                :directory => last_dir.to_s.empty? ? nil : last_dir)
      return unless dir
      Sketchup.write_default(PREFS, 'smd_dir', dir)

      r = write_smd_package(model,
                            :entities => ents, :modelname => res[0], :scale => scale,
                            :origin_object => res[2] == c_sel,
                            :collision => { c_phys => :phys, c_box => :box }[res[3]] || :none,
                            :static => res[4] == c_static, :extras => res[5] == c_extras,
                            :dir => dir)
      msg = tr("Modello \"#{r[:modelname]}\" esportato in:\n#{dir}\n\n" \
               "Triangoli: #{r[:triangles]}\nMateriali: #{r[:materials].join(', ')}\n" \
               "Parti di collisione: #{r[:hulls]}\nTexture salvate: #{r[:textures]}\n",
               "Model \"#{r[:modelname]}\" exported to:\n#{dir}\n\n" \
               "Triangles: #{r[:triangles]}\nMaterials: #{r[:materials].join(', ')}\n" \
               "Collision parts: #{r[:hulls]}\nTextures saved: #{r[:textures]}\n")
      if res[5] == c_extras
        msg << tr("\nPassi successivi:\n• converti le immagini PNG in VTF (es. con VTFEdit)\n" \
                  "• copia la cartella materials nel gioco\n• compila il file .qc con studiomdl (o Crowbar)\n",
                  "\nNext steps:\n• convert the PNG images to VTF (e.g. with VTFEdit)\n" \
                  "• copy the materials folder into the game\n• compile the .qc file with studiomdl (or Crowbar)\n")
      end
      unless r[:warnings].empty?
        msg << tr("\nAvvisi:\n", "\nWarnings:\n") + r[:warnings].first(8).map { |w| "• #{w}" }.join("\n")
      end
      UI.messagebox(msg)
    rescue StandardError => e
      UI.messagebox(tr("Errore durante l'esportazione SMD:\n", "Error during SMD export:\n") + e.message)
      puts e.backtrace.join("\n")
    end

    # Manuali: PDF (nome con citazione di Half-Life 2), altrimenti HTML, altrimenti riassunto.
    MANUALS = {
      'it' => ['Wake_up_and_smell_the_ashes_IT.pdf', 'manuale_it.html'],
      'en' => ['Wake_up_and_smell_the_ashes_EN.pdf', 'manual_en.html']
    }.freeze

    def self.help(lang = 'it')
      docs = File.join(File.dirname(__FILE__), 'docs')
      path = MANUALS[lang == 'en' ? 'en' : 'it'].map { |n| File.join(docs, n) }.find { |p| File.exist?(p) }
      if path
        UI.openURL('file:///' + File.expand_path(path).tr('\\', '/').gsub(' ', '%20'))
      else
        help_text
      end
    end

    def self.toggle_language
      self.lang = en? ? 'it' : 'en'
      UI.messagebox(tr("Lingua impostata: italiano.\nI testi del menu cambieranno al prossimo avvio di SketchUp; " \
                       'finestre e messaggi sono già in italiano.',
                       "Language set to English.\nThe menu labels will change the next time SketchUp starts; " \
                       'dialogs and messages are already in English.'))
    end

    def self.help_text
      return UI.messagebox(HELP_EN) if en?
      UI.messagebox(<<-TXT)
Lambda Hammer Bridge — SketchUp ↔ Hammer

• Ogni brush è un gruppo o componente chiuso e convesso.
• I gruppi possono essere annidati: la struttura diventa un gruppo di Hammer.
• Nome del materiale = percorso del .vmt, ad es. "concrete/concretewall01a".
• Entità punto: oggetto chiamato "ENT.classname" (es. ENT.light, ENT.info_player_start)
  oppure impostato con "Imposta entità…". Posizione e rotazione vengono esportate.
• Entità brush (func_detail, trigger_once, ...): gruppo chiamato "ENT.func_detail"
  che contiene i brush.
• Skybox: oggetto chiamato "SKY.nome_skybox".
• I livelli diventano visgroup di Hammer.

Importa VMF
• Ricostruisce i brush dai piani, con gruppi, visgroup (livelli) e oggetti nascosti.
• Entità punto e brush mantengono tutte le proprietà e le connessioni (Output),
  quindi un nuovo export ricrea la stessa mappa.
• Cartella texture facoltativa: immagini con lo stesso percorso del materiale,
  es. <cartella>/brick/brickwall001a.png (si ottengono dai .vtf con VTFEdit).
  In quel caso l'allineamento delle texture viene ricostruito.
• I displacement vengono importati piatti.

Esporta SMD (modelli e props)
• Esporta la selezione (o tutto il modello) come .smd, più collisione, .qc e .vmt.
• Spigoli ammorbiditi/smussati = superficie liscia; gli altri restano netti.
• Collisione: gruppi chiamati "PHYS" (o "..._phys"), ognuno convesso e chiuso,
  oppure la scatola di ingombro.
• Un oggetto chiamato "SMD_nome" o "nome_SMD" dà il nome al modello;
  può contenere un percorso, es. "props_highway/bridge_smd".
• Le facce devono avere il lato anteriore verso l'esterno: in Source il retro è invisibile.
      TXT
    end

    HELP_EN = <<-TXT.freeze
Lambda Hammer Bridge — SketchUp ↔ Hammer

• Every brush is a closed, convex group or component.
• Groups can be nested: the structure becomes a Hammer group.
• Material name = path of the .vmt, e.g. "concrete/concretewall01a".
• Point entities: object named "ENT.classname" (e.g. ENT.light, ENT.info_player_start)
  or set with "Set entity…". Position and rotation are exported.
• Brush entities (func_detail, trigger_once, ...): group named "ENT.func_detail"
  containing the brushes.
• Skybox: object named "SKY.skybox_name".
• Tags/layers become Hammer visgroups.

Import VMF
• Rebuilds brushes from their planes, with groups, visgroups (layers) and hidden objects.
• Point and brush entities keep all their properties and connections (Outputs),
  so exporting again recreates the same map.
• Optional texture folder: images with the same path as the material,
  e.g. <folder>/brick/brickwall001a.png (exported from the .vtf files with VTFEdit).
  Texture alignment is then rebuilt too.
• Displacements are imported flat.

Export SMD (models and props)
• Exports the selection (or the whole model) as .smd, plus collision, .qc and .vmt.
• Softened/smoothed edges = smooth surface; the others stay sharp.
• Collision: groups named "PHYS" (or "..._phys"), each convex and closed,
  or the bounding box.
• An object named "SMD_name" or "name_SMD" gives the model its name;
  it can contain a path, e.g. "props_highway/bridge_smd".
• Faces must have their front side facing outwards: in Source the back is invisible.
    TXT

    unless file_loaded?(__FILE__)
      menu = UI.menu('Plugins').add_submenu('Lambda Hammer Bridge')
      menu.add_item(tr('Esporta VMF…', 'Export VMF…')) { export }
      menu.add_item(tr('Importa VMF…', 'Import VMF…')) { import }
      menu.add_item(tr('Esporta SMD (modello)…', 'Export SMD (model)…')) { export_smd }
      menu.add_separator
      menu.add_item(tr('Libreria entità e materiali…', 'Entity and material library…')) { Library.show }
      menu.add_item(tr('Verifica brush', 'Check brushes')) { check }
      menu.add_item(tr('Imposta entità…', 'Set entity…')) { edit_entity }
      menu.add_separator
      menu.add_item(tr('Crea mappa di esempio', 'Create sample map')) { SampleMap.build(Sketchup.active_model) }
      menu.add_item(tr('Esegui autotest', 'Run self-test')) { Tests.run_with_report }
      menu.add_separator
      menu.add_item('Guida (italiano)') { help('it') }
      menu.add_item('Guide (English)') { help('en') }
      menu.add_item(tr('Lingua: italiano → English', 'Language: English → italiano')) { toggle_language }
      file_loaded(__FILE__)
    end
  end
end
