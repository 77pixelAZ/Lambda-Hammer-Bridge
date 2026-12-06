# encoding: UTF-8
# Genera il testo di un file .vmf (Valve Map Format) da strutture dati semplici.
# Nessuna dipendenza dalle API di SketchUp.
#
# Struttura attesa:
#   map = {
#     :skyname   => 'sky_day01_01',
#     :visgroups => [{ :id, :name, :color => [r,g,b] }],
#     :groups    => [{ :id, :parent => id_o_nil }],
#     :solids    => [solid],              # brush del mondo
#     :entities  => [{ :classname, :keyvalues => {k=>v}, :origin => [x,y,z] o nil,
#                      :angles => [p,y,r] o nil, :solids => [solid] }],
#     :camera    => { :position => [x,y,z], :look => [x,y,z] } o nil
#   }
#   solid = { :sides => [side], :visgroup => id_o_nil, :group => id_o_nil, :color => [r,g,b] }
#   side  = { :points => [p1,p2,p3], :material => 'x/y',
#             :uaxis => [[x,y,z], shift, scale], :vaxis => [[x,y,z], shift, scale] }

module Andrea
  module VmfExporter
    class VmfWriter
      def initialize
        @next_id = 0
        @lines = []
        @depth = 0
      end

      def write(map)
        block('versioninfo') do
          kv('editorversion', '400')
          kv('editorbuild', '8864')
          kv('mapversion', '1')
          kv('formatversion', '100')
          kv('prefab', '0')
        end

        block('visgroups') do
          (map[:visgroups] || []).each do |vg|
            block('visgroup') do
              kv('name', vg[:name])
              kv('visgroupid', vg[:id])
              kv('color', vg[:color].join(' '))
            end
          end
        end

        block('viewsettings') do
          kv('bSnapToGrid', '1')
          kv('bShowGrid', '1')
          kv('bShowLogicalGrid', '0')
          kv('nGridSpacing', '16')
          kv('bShow3DGrid', '0')
        end

        block('world') do
          kv('id', new_id)
          kv('mapversion', '1')
          kv('classname', 'worldspawn')
          kv('skyname', map[:skyname] || 'sky_day01_01')
          kv('maxpropscreenwidth', '-1')
          kv('detailvbsp', 'detail.vbsp')
          kv('detailmaterial', 'detail/detailsprites')
          (map[:solids] || []).each { |s| solid(s) }
          (map[:groups] || []).each do |g|
            block('group') do
              kv('id', g[:id])
              block('editor') do
                kv('color', '0 200 200')
                kv('groupid', g[:parent]) if g[:parent]
                kv('visgroupshown', '1')
                kv('visgroupautoshown', '1')
              end
            end
          end
        end

        (map[:entities] || []).each { |e| entity(e) }

        # telecamera 3D di Hammer: la stessa inquadratura che c'era in SketchUp
        cam = map[:camera]
        block('cameras') do
          if cam && cam[:position] && cam[:look]
            kv('activecamera', '0')
            block('camera') do
              kv('position', "[#{vec(cam[:position])}]")
              kv('look', "[#{vec(cam[:look])}]")
            end
          else
            kv('activecamera', '-1')
          end
        end
        block('cordon') do
          kv('mins', '(-1024 -1024 -1024)')
          kv('maxs', '(1024 1024 1024)')
          kv('active', '0')
        end

        @lines.join("\n") + "\n"
      end

      private

      def new_id
        @next_id += 1
      end

      def f(x)
        Geo.fmt(x)
      end

      def vec(v)
        v.map { |c| f(c) }.join(' ')
      end

      def esc(s)
        s.to_s.tr('"', "'").gsub(/[\r\n]+/, ' ')
      end

      def kv(k, v)
        @lines << "#{"\t" * @depth}\"#{esc(k)}\" \"#{esc(v)}\""
      end

      def block(name)
        @lines << "#{"\t" * @depth}#{name}"
        @lines << "#{"\t" * @depth}{"
        @depth += 1
        yield
        @depth -= 1
        @lines << "#{"\t" * @depth}}"
      end

      def axis(a)
        dir, shift, scale = a
        "[#{vec(dir)} #{f(shift)}] #{f(scale)}"
      end

      def solid(s)
        block('solid') do
          kv('id', new_id)
          s[:sides].each do |side|
            block('side') do
              kv('id', new_id)
              kv('plane', side[:points].map { |p| "(#{vec(p)})" }.join(' '))
              kv('material', side[:material])
              kv('uaxis', axis(side[:uaxis]))
              kv('vaxis', axis(side[:vaxis]))
              kv('rotation', '0')
              kv('lightmapscale', '16')
              kv('smoothing_groups', '0')
            end
          end
          block('editor') do
            kv('color', (s[:color] || [0, 180, 230]).join(' '))
            kv('visgroupid', s[:visgroup]) if s[:visgroup]
            kv('groupid', s[:group]) if s[:group]
            kv('visgroupshown', '1')
            kv('visgroupautoshown', '1')
          end
        end
      end

      def entity(e)
        block('entity') do
          kv('id', new_id)
          kv('classname', e[:classname])
          (e[:keyvalues] || {}).each { |k, v| kv(k, v) }
          kv('angles', vec(e[:angles])) if e[:angles] && !(e[:keyvalues] || {}).key?('angles')
          kv('origin', vec(e[:origin])) if e[:origin]
          unless (e[:connections] || []).empty?
            block('connections') { e[:connections].each { |k, v| kv(k, v) } }
          end
          (e[:solids] || []).each { |s| solid(s) }
          block('editor') do
            kv('color', e[:solids] && !e[:solids].empty? ? '220 30 220' : '0 255 0')
            kv('visgroupid', e[:visgroup]) if e[:visgroup]
            kv('visgroupshown', '1')
            kv('visgroupautoshown', '1')
            kv('logicalpos', '[0 0]')
          end
        end
      end
    end
  end
end
