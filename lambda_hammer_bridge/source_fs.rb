# encoding: UTF-8
# Accesso in sola lettura ai file dei giochi Source: ricerca dei giochi installati,
# gameinfo.txt, archivi VPK, materiali VMT e texture VTF (convertite in PNG).
# Nessuna dipendenza dalle API di SketchUp.

require 'zlib'

module Andrea
  module VmfExporter
    # Percorsi dipendenti dal sistema operativo (Windows, macOS, Wine su Linux).
    module Platform
      module_function

      def windows?
        (RUBY_PLATFORM =~ /mswin|mingw|cygwin/) ? true : false
      end

      def mac?
        (RUBY_PLATFORM =~ /darwin/) ? true : false
      end

      def home
        (ENV['HOME'] || ENV['USERPROFILE'] || Dir.pwd).to_s.tr('\\', '/')
      end

      # Cartella home Linux vista da Wine (es. "Z:/home/utente"), nil fuori da Wine.
      def wine_home
        h = ENV['WINEHOMEDIR'].to_s.sub(/\A\\\?\?\\/, '').tr('\\', '/')
        h.empty? ? nil : h
      end

      # Cartella dati dell'utente in cui salvare la cache.
      def data_dir
        if windows? && ENV['APPDATA']
          File.join(ENV['APPDATA'].tr('\\', '/'), 'SketchUp')
        elsif mac?
          File.join(home, 'Library', 'Caches', 'SketchUp')
        else
          File.join(home, '.cache', 'SketchUp')
        end
      end

      def temp_dir
        (ENV['TEMP'] || ENV['TMPDIR'] || ENV['TMP'] || '/tmp').to_s.tr('\\', '/')
      end

      # Cartelle in cui Steam può essere installato, oltre a quella letta dal registro.
      def steam_candidates
        list = []
        if mac?
          list << File.join(home, 'Library', 'Application Support', 'Steam')
        elsif windows?
          %w(ProgramFiles(x86) ProgramFiles).each { |v| list << File.join(ENV[v].to_s, 'Steam') if ENV[v] }
          if (wh = wine_home)
            list << File.join(wh, '.steam', 'steam')
            list << File.join(wh, '.local', 'share', 'Steam')
          end
        else
          list << File.join(home, '.steam', 'steam')
          list << File.join(home, '.local', 'share', 'Steam')
        end
        list
      end

      # URL file:// valido sia per "C:/..." sia per "/Users/...".
      def file_url(path)
        p = File.expand_path(path).tr('\\', '/')
        p = '/' + p unless p.start_with?('/')
        'file://' + p.gsub('%', '%25').gsub(' ', '%20').gsub('#', '%23')
      end
    end

    module SourceFS
      module_function

      # ---------------- giochi installati ----------------

      def steam_roots
        roots = []
        begin
          require 'win32/registry'
          Win32::Registry::HKEY_CURRENT_USER.open('Software\Valve\Steam') do |reg|
            roots << reg['SteamPath'].to_s
          end
        rescue StandardError, LoadError
          nil
        end
        roots.concat(Platform.steam_candidates)
        roots =roots.map { |r| r.tr('\\', '/') }.select { |r| File.directory?(r) }
        libs = []
        roots.each do |r|
          libs << r
          [File.join(r, 'steamapps', 'libraryfolders.vdf'), File.join(r, 'config', 'libraryfolders.vdf')].each do |vdf|
            next unless File.file?(vdf)
            File.binread(vdf).scan(/"path"\s+"([^"]+)"/) { |m| libs << m[0].gsub('\\\\', '/').tr('\\', '/') }
          end
        end
        libs.map { |l| l.sub(%r{/+\z}, '') }.uniq { |l| l.downcase }.select { |l| File.directory?(l) }
      end

      # Restituisce [{ :name, :dir }] per ogni cartella con gameinfo.txt.
      def find_games
        games = []
        steam_roots.each do |lib|
          Dir.glob(File.join(lib, 'steamapps', 'common', '*', '*', 'gameinfo.txt')).each do |gi|
            dir = File.dirname(gi)
            title = File.binread(gi)[/^\s*game\s+"([^"]+)"/i, 1] || File.basename(dir)
            games << { :name => "#{title} (#{File.basename(dir)})", :dir => dir }
          end
        end
        games = games.uniq { |g| g[:dir].downcase }
        # nomi uguali (es. due copie di hl2): aggiungo la cartella del gioco Steam
        games.group_by { |g| g[:name].downcase }.each_value do |same|
          next if same.size < 2
          same.each { |g| g[:name] = "#{g[:name]} - #{File.basename(File.dirname(g[:dir]))}" }
        end
        games.sort_by { |g| g[:name].downcase }
      end

      # ---------------- percorsi di ricerca ----------------

      # Elenco ordinato di sorgenti: [:vpk, percorso_dir_vpk] o [:dir, cartella]
      def search_paths(game_dir)
        game_dir = game_dir.tr('\\', '/').sub(%r{/+\z}, '')
        root = File.dirname(game_dir)
        out = []
        gi = File.join(game_dir, 'gameinfo.txt')
        if File.file?(gi)
          text = File.binread(gi)
          sp = text[/SearchPaths\s*\{(.*?)\}/m, 1].to_s
          sp.each_line do |line|
            line = line.sub(%r{//.*}, '').strip
            next if line.empty?
            key, val = line.scan(/"[^"]*"|\S+/).map { |t| t.delete('"') }
            next unless key && val && key.downcase.split('+').any? { |k| k == 'game' || k == 'mod' }
            val = val.sub('|all_source_engine_paths|', root + '/').sub('|gameinfo_path|', game_dir + '/')
            val = File.join(root, val) unless val =~ %r{\A[a-z]:/}i || val.start_with?('/')
            val = val.sub(%r{/\.\z}, '').sub(%r{/+\z}, '')
            if val.end_with?('/*')
              # es. "tf/custom/*": ogni sottocartella e ogni .vpk, in ordine alfabetico
              Dir.glob(val).sort_by(&:downcase).each do |p|
                if File.directory?(p)
                  out << [:dir, p]
                elsif p =~ /\.vpk\z/i && p !~ /_\d{3}\.vpk\z/i
                  out << [:vpk, p]
                end
              end
              next
            end
            next if val.include?('*')
            if val =~ /\.vpk\z/i
              dirvpk = val.sub(/\.vpk\z/i, '_dir.vpk')
              out << [:vpk, dirvpk] if File.file?(dirvpk)
            elsif File.directory?(val)
              out << [:dir, val]
              Dir.glob(File.join(val, 'pak01_dir.vpk')).each { |p| out << [:vpk, p] }
            end
          end
        end
        out << [:dir, game_dir] if out.empty?
        Dir.glob(File.join(game_dir, '*_dir.vpk')).each { |p| out << [:vpk, p] } if out.none? { |t, _| t == :vpk }
        out.uniq
      end

      # ---------------- VPK ----------------

      class Vpk
        attr_reader :entries

        def initialize(dir_path)
          @dir_path = dir_path
          @base = dir_path.sub(/_dir\.vpk\z/i, '')
          @entries = {}
          read_tree
        end

        def read_tree
          data = File.binread(@dir_path)
          sig, version, tree_size = data[0, 12].unpack('VVV')
          raise "#{@dir_path}: non è un VPK" unless sig == 0x55aa1234
          header = version == 2 ? 28 : 12
          @data_start = header + tree_size
          pos = header
          read_str = lambda do
            e = data.index("\0", pos)
            s = data[pos...e]
            pos = e + 1
            s
          end
          loop do
            ext = read_str.call
            break if ext.empty?
            loop do
              path = read_str.call
              break if path.empty?
              loop do
                name = read_str.call
                break if name.empty?
                _crc, preload, arch, offset, length, _term = data[pos, 18].unpack('VvvVVv')
                pos += 18
                pre = preload > 0 ? data[pos, preload] : ''
                pos += preload
                full = (path == ' ' ? name : "#{path}/#{name}") + (ext == ' ' ? '' : ".#{ext}")
                @entries[full.downcase] = [arch, offset, length, pre]
              end
            end
          end
        end

        def read(path)
          e = @entries[path.downcase]
          return nil unless e
          arch, offset, length, pre = e
          return pre if length == 0
          file = arch == 0x7fff ? @dir_path : format('%s_%03d.vpk', @base, arch)
          off = arch == 0x7fff ? @data_start + offset : offset
          File.open(file, 'rb') do |f|
            f.seek(off)
            pre + f.read(length).to_s
          end
        end
      end

      # ---------------- file system di un gioco ----------------

      class Game
        attr_reader :dir

        def initialize(game_dir)
          @dir = game_dir
          @sources = SourceFS.search_paths(game_dir).map do |type, p|
            begin
              type == :vpk ? [:vpk, Vpk.new(p)] : [:dir, p]
            rescue StandardError
              nil
            end
          end.compact
        end

        def read(path)
          path = path.tr('\\', '/').downcase
          @sources.each do |type, src|
            if type == :vpk
              d = src.read(path)
              return d if d
            else
              f = File.join(src, path)
              return File.binread(f) if File.file?(f)
            end
          end
          nil
        end

        # Tutti i materiali (percorso senza "materials/" e senza ".vmt"), ordinati.
        def material_list
          @material_list ||= begin
            set = {}
            @sources.each do |type, src|
              if type == :vpk
                src.entries.each_key do |k|
                  set[k[10..-5]] = true if k.start_with?('materials/') && k.end_with?('.vmt')
                end
              else
                base = File.join(src, 'materials')
                next unless File.directory?(base)
                Dir.glob(File.join(base, '**', '*.vmt')).each do |f|
                  set[f[(base.size + 1)..-5].downcase] = true
                end
              end
            end
            set.keys.sort
          end
        end

        # Legge un VMT e restituisce [shader, { chiave => valore }] (segue "include" delle patch).
        def vmt(material, depth = 0)
          text = read("materials/#{material.sub(/\.vmt\z/i, '')}.vmt")
          return nil unless text
          text = text.force_encoding('BINARY')
          shader = text[/\A\s*(?:\/\/[^\n]*\s*)*"?([A-Za-z0-9_]+)"?/, 1].to_s.downcase
          kv = {}
          text.scan(/"?(\$?[%A-Za-z0-9_]+)"?[ \t]+(?:"([^"\r\n]*)"|([^\s"{}]+))/) do |k, q, bare|
            kv[k.downcase] ||= (q || bare)
          end
          if shader == 'patch' && kv['include'] && depth < 3
            inc = kv['include'].tr('\\', '/').sub(%r{\Amaterials/}i, '').sub(/\.vmt\z/i, '')
            base = vmt(inc, depth + 1)
            return [base[0], base[1].merge(kv)] if base
          end
          [shader, kv]
        end

        # Texture di base di un materiale come PNG nella cartella cache.
        # Restituisce { :png, :width, :height } (dimensioni originali) oppure nil.
        def texture_png(material, cache_dir, max_size = 512)
          _shader, kv = vmt(material)
          return nil unless kv
          tex = kv['$basetexture'] || kv['%tooltexture']
          return nil unless tex
          tex = tex.tr('\\', '/').gsub(%r{/{2,}}, '/').sub(%r{\A/+}, '').sub(%r{\Amaterials/}i, '')
                   .sub(/\.vtf\z/i, '').strip.downcase
          png = File.join(cache_dir, "#{tex}.png")
          meta = png + '.size'
          if File.file?(png) && File.file?(meta)
            w, h = File.read(meta).split.map(&:to_i)
            return { :png => png, :width => w, :height => h }
          end
          data = read("materials/#{tex}.vtf")
          return nil unless data
          img = Vtf.decode(data, max_size)
          return nil unless img
          require 'fileutils'
          FileUtils.mkdir_p(File.dirname(png))
          File.open(png, 'wb') { |f| f.write(Png.encode(img[:pixels], img[:w], img[:h])) }
          File.open(meta, 'w') { |f| f.write("#{img[:orig_w]} #{img[:orig_h]}") }
          { :png => png, :width => img[:orig_w], :height => img[:orig_h] }
        end
      end

      # ---------------- VTF ----------------

      module Vtf
        module_function

        # formato => [byte per pixel o :dxt1/:dxt3/:dxt5]
        FORMATS = {
          0 => 4, 1 => 4, 2 => 3, 3 => 3, 5 => 1, 6 => 2, 8 => 1, 11 => 4, 12 => 4, 16 => 4,
          13 => :dxt1, 20 => :dxt1, 14 => :dxt3, 15 => :dxt5
        }.freeze

        def mip_size(fmt, w, h)
          case FORMATS[fmt]
          when :dxt1 then [(w + 3) / 4, 1].max * [(h + 3) / 4, 1].max * 8
          when :dxt3, :dxt5 then [(w + 3) / 4, 1].max * [(h + 3) / 4, 1].max * 16
          else w * h * FORMATS[fmt]
          end
        end

        # Restituisce { :pixels (RGBA, stringa binaria), :w, :h, :orig_w, :orig_h } o nil.
        def decode(data, max_size = 512)
          return nil unless data && data[0, 4] == "VTF\0"
          data = data.force_encoding('BINARY')
          v_major, v_minor, header_size = data[4, 12].unpack('VVV')
          width, height, flags, frames = data[16, 10].unpack('vvVv')
          fmt = data[52, 4].unpack('l<')[0]
          mips = data[56].ord
          low_fmt = data[57, 4].unpack('l<')[0]
          low_w = data[61].ord
          low_h = data[62].ord
          depth = (v_major == 7 && v_minor >= 2) ? [data[63, 2].unpack('v')[0], 1].max : 1
          return nil unless FORMATS.key?(fmt)
          faces = (flags & 0x4000) != 0 ? 6 : 1
          frames = [frames, 1].max

          high_offset = nil
          if v_major == 7 && v_minor >= 3
            nres = data[68, 4].unpack('V')[0]
            nres.times do |i|
              tag = data[80 + i * 8, 3]
              off = data[80 + i * 8 + 4, 4].unpack('V')[0]
              high_offset = off if tag == "\x30\x00\x00".b
            end
          end
          unless high_offset
            low = low_fmt >= 0 && FORMATS.key?(low_fmt) && low_w > 0 ? mip_size(low_fmt, low_w, low_h) : 0
            high_offset = header_size + low
          end

          # mipmap da usare: il primo con lato <= max_size
          m = 0
          m += 1 while m < mips - 1 && ([width >> m, 1].max > max_size || [height >> m, 1].max > max_size)
          off = high_offset
          (mips - 1).downto(m + 1) do |k|
            off += mip_size(fmt, [width >> k, 1].max, [height >> k, 1].max) * frames * faces * depth
          end
          w = [width >> m, 1].max
          h = [height >> m, 1].max
          raw = data[off, mip_size(fmt, w, h)]
          return nil unless raw && raw.bytesize == mip_size(fmt, w, h)
          px = to_rgba(raw, fmt, w, h)
          px ? { :pixels => px, :w => w, :h => h, :orig_w => width, :orig_h => height } : nil
        end

        def to_rgba(raw, fmt, w, h)
          b = raw.unpack('C*')
          case fmt
          when 0 then raw
          when 1 then pack_px(b, 4) { |i| [b[i + 3], b[i + 2], b[i + 1], b[i]] }
          when 2 then pack_px(b, 3) { |i| [b[i], b[i + 1], b[i + 2], 255] }
          when 3 then pack_px(b, 3) { |i| [b[i + 2], b[i + 1], b[i], 255] }
          when 5 then pack_px(b, 1) { |i| [b[i], b[i], b[i], 255] }
          when 6 then pack_px(b, 2) { |i| [b[i], b[i], b[i], b[i + 1]] }
          when 8 then pack_px(b, 1) { |i| [255, 255, 255, b[i]] }
          when 11 then pack_px(b, 4) { |i| [b[i + 1], b[i + 2], b[i + 3], b[i]] }
          when 12 then pack_px(b, 4) { |i| [b[i + 2], b[i + 1], b[i], b[i + 3]] }
          when 16 then pack_px(b, 4) { |i| [b[i + 2], b[i + 1], b[i], 255] }
          when 13, 20 then dxt(b, w, h, :dxt1)
          when 14 then dxt(b, w, h, :dxt3)
          when 15 then dxt(b, w, h, :dxt5)
          end
        end

        def pack_px(b, step)
          out = []
          i = 0
          while i < b.size
            out.concat(yield(i))
            i += step
          end
          out.pack('C*')
        end

        def rgb565(c)
          r = (c >> 11) & 31
          g = (c >> 5) & 63
          bl = c & 31
          [(r << 3) | (r >> 2), (g << 2) | (g >> 4), (bl << 3) | (bl >> 2)]
        end

        def dxt(b, w, h, kind)
          out = Array.new(w * h * 4, 255)
          bw = [(w + 3) / 4, 1].max
          bh = [(h + 3) / 4, 1].max
          pos = 0
          bh.times do |by|
            bw.times do |bx|
              alpha = nil
              if kind == :dxt3
                alpha = (0...16).map { |k| ((b[pos + k / 2] >> ((k % 2) * 4)) & 15) * 17 }
                pos += 8
              elsif kind == :dxt5
                a0 = b[pos]
                a1 = b[pos + 1]
                bits = 0
                6.times { |k| bits |= b[pos + 2 + k] << (8 * k) }
                pal = [a0, a1]
                if a0 > a1
                  (1..6).each { |k| pal << ((7 - k) * a0 + k * a1) / 7 }
                else
                  (1..4).each { |k| pal << ((5 - k) * a0 + k * a1) / 5 }
                  pal << 0 << 255
                end
                alpha = (0...16).map { |k| pal[(bits >> (3 * k)) & 7] }
                pos += 8
              end
              c0 = b[pos] | (b[pos + 1] << 8)
              c1 = b[pos + 2] | (b[pos + 3] << 8)
              idx = b[pos + 4] | (b[pos + 5] << 8) | (b[pos + 6] << 16) | (b[pos + 7] << 24)
              pos += 8
              p0 = rgb565(c0)
              p1 = rgb565(c1)
              cols = [p0 + [255], p1 + [255]]
              if c0 > c1 || kind != :dxt1
                cols << (0..2).map { |k| (2 * p0[k] + p1[k]) / 3 } + [255]
                cols << (0..2).map { |k| (p0[k] + 2 * p1[k]) / 3 } + [255]
              else
                cols << (0..2).map { |k| (p0[k] + p1[k]) / 2 } + [255]
                cols << [0, 0, 0, 0]
              end
              16.times do |k|
                x = bx * 4 + (k % 4)
                y = by * 4 + (k / 4)
                next if x >= w || y >= h
                col = cols[(idx >> (2 * k)) & 3]
                o = (y * w + x) * 4
                out[o] = col[0]
                out[o + 1] = col[1]
                out[o + 2] = col[2]
                out[o + 3] = alpha ? alpha[k] : col[3]
              end
            end
          end
          out.pack('C*')
        end
      end

      # ---------------- PNG ----------------

      module Png
        module_function

        def chunk(type, data)
          [data.bytesize].pack('N') + type + data + [Zlib.crc32(type + data)].pack('N')
        end

        def encode(rgba, w, h)
          rows = String.new.force_encoding('BINARY')
          h.times { |y| rows << "\0" << rgba.byteslice(y * w * 4, w * 4) }
          "\x89PNG\r\n\x1a\n".b +
            chunk('IHDR'.b, [w, h, 8, 6, 0, 0, 0].pack('NNCCCCC')) +
            chunk('IDAT'.b, Zlib::Deflate.deflate(rows)) +
            chunk('IEND'.b, ''.b)
        end
      end
    end
  end
end
