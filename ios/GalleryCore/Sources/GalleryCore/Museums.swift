import Foundation

/// 앱이 이미 아는 장소. 지도 검색 결과도 같은 모양으로 다룹니다.
public struct Museum: Hashable, Sendable, Identifiable {
    public var name: String
    public var country: String
    public var city: String
    public var coordinate: Coordinate?
    /// 찍은 시각을 현지 시각으로 보여 주는 데 씁니다.
    public var timeZoneID: String?
    public var id: String { "\(name)|\(city)|\(country)" }

    public init(name: String, country: String = "", city: String = "", coordinate: Coordinate? = nil, timeZoneID: String? = nil) {
        self.name = name
        self.country = country
        self.city = city
        self.coordinate = coordinate
        self.timeZoneID = timeZoneID
    }
}

/// 사진 위치에서 가장 가까운 미술관
public func nearestMuseum(to point: Coordinate, in museums: [Museum], within limit: Double = 250) -> Museum? {
    museums
        .compactMap { museum in museum.coordinate.map { (museum, point.meters(to: $0)) } }
        .filter { $0.1 <= limit }
        .min { $0.1 < $1.1 }?.0
}

/// 앱에 들어 있는 미술관 목록. 인터넷 없이 위치를 맞춰 볼 때 씁니다. 자유롭게 추가하세요.
public enum MuseumDirectory {
    public static let all: [Museum] = rows.map { row in
        Museum(name: row.0, country: row.1, city: row.2, coordinate: Coordinate(latitude: row.3, longitude: row.4), timeZoneID: row.5)
    }

    // (이름, 국가, 도시, 위도, 경도, 시간대)
    private static let rows: [(String, String, String, Double, Double, String)] = [
        ("국립중앙박물관", "대한민국", "서울", 37.5239, 126.9805, "Asia/Seoul"),
        ("국립현대미술관 서울", "대한민국", "서울", 37.5788, 126.9800, "Asia/Seoul"),
        ("국립현대미술관 덕수궁", "대한민국", "서울", 37.5660, 126.9741, "Asia/Seoul"),
        ("국립현대미술관 과천", "대한민국", "과천", 37.4313, 127.0203, "Asia/Seoul"),
        ("국립현대미술관 청주", "대한민국", "청주", 36.6573, 127.4895, "Asia/Seoul"),
        ("서울시립미술관", "대한민국", "서울", 37.5641, 126.9738, "Asia/Seoul"),
        ("리움미술관", "대한민국", "서울", 37.5385, 126.9990, "Asia/Seoul"),
        ("예술의전당 한가람미술관", "대한민국", "서울", 37.4797, 127.0137, "Asia/Seoul"),
        ("아모레퍼시픽미술관", "대한민국", "서울", 37.5287, 126.9686, "Asia/Seoul"),
        ("대림미술관", "대한민국", "서울", 37.5776, 126.9735, "Asia/Seoul"),
        ("동대문디자인플라자(DDP)", "대한민국", "서울", 37.5665, 127.0092, "Asia/Seoul"),
        ("호암미술관", "대한민국", "용인", 37.2936, 127.1927, "Asia/Seoul"),
        ("뮤지엄 산", "대한민국", "원주", 37.4157, 127.8230, "Asia/Seoul"),
        ("부산시립미술관", "대한민국", "부산", 35.1667, 129.1370, "Asia/Seoul"),
        ("부산현대미술관", "대한민국", "부산", 35.1089, 128.9427, "Asia/Seoul"),
        ("대구미술관", "대한민국", "대구", 35.8273, 128.6741, "Asia/Seoul"),
        ("제주도립미술관", "대한민국", "제주", 33.4526, 126.4894, "Asia/Seoul"),
        ("국립서양미술관", "일본", "도쿄", 35.7154, 139.7758, "Asia/Tokyo"),
        ("도쿄국립박물관", "일본", "도쿄", 35.7189, 139.7765, "Asia/Tokyo"),
        ("모리미술관", "일본", "도쿄", 35.6605, 139.7292, "Asia/Tokyo"),
        ("국립신미술관", "일본", "도쿄", 35.6653, 139.7264, "Asia/Tokyo"),
        ("지추미술관", "일본", "나오시마", 34.4498, 133.9860, "Asia/Tokyo"),
        ("가나자와 21세기 미술관", "일본", "가나자와", 36.5609, 136.6582, "Asia/Tokyo"),
        ("오하라 미술관", "일본", "구라시키", 34.5960, 133.7705, "Asia/Tokyo"),
        ("국립고궁박물원", "대만", "타이베이", 25.1024, 121.5485, "Asia/Taipei"),
        ("M+", "홍콩", "홍콩", 22.3010, 114.1594, "Asia/Hong_Kong"),
        ("내셔널 갤러리 싱가포르", "싱가포르", "싱가포르", 1.2903, 103.8515, "Asia/Singapore"),
        ("루브르 박물관", "프랑스", "파리", 48.8606, 2.3376, "Europe/Paris"),
        ("오르세 미술관", "프랑스", "파리", 48.8600, 2.3266, "Europe/Paris"),
        ("오랑주리 미술관", "프랑스", "파리", 48.8638, 2.3227, "Europe/Paris"),
        ("퐁피두 센터", "프랑스", "파리", 48.8606, 2.3522, "Europe/Paris"),
        ("로댕 미술관", "프랑스", "파리", 48.8553, 2.3158, "Europe/Paris"),
        ("루이비통 재단 미술관", "프랑스", "파리", 48.8766, 2.2633, "Europe/Paris"),
        ("내셔널 갤러리", "영국", "런던", 51.5089, -0.1283, "Europe/London"),
        ("테이트 모던", "영국", "런던", 51.5076, -0.0994, "Europe/London"),
        ("테이트 브리튼", "영국", "런던", 51.4911, -0.1278, "Europe/London"),
        ("코톨드 갤러리", "영국", "런던", 51.5117, -0.1175, "Europe/London"),
        ("영국박물관", "영국", "런던", 51.5194, -0.1270, "Europe/London"),
        ("빅토리아 앤 앨버트 박물관", "영국", "런던", 51.4966, -0.1722, "Europe/London"),
        ("반 고흐 미술관", "네덜란드", "암스테르담", 52.3584, 4.8811, "Europe/Amsterdam"),
        ("암스테르담 국립미술관", "네덜란드", "암스테르담", 52.3600, 4.8852, "Europe/Amsterdam"),
        ("마우리츠하위스 미술관", "네덜란드", "헤이그", 52.0804, 4.3143, "Europe/Amsterdam"),
        ("크뢸러 뮐러 미술관", "네덜란드", "오테를로", 52.0956, 5.8169, "Europe/Amsterdam"),
        ("벨기에 왕립미술관", "벨기에", "브뤼셀", 50.8420, 4.3580, "Europe/Brussels"),
        ("알테 피나코테크", "독일", "뮌헨", 48.1483, 11.5700, "Europe/Berlin"),
        ("베를린 회화관", "독일", "베를린", 52.5085, 13.3654, "Europe/Berlin"),
        ("베를린 구 국립미술관", "독일", "베를린", 52.5208, 13.3981, "Europe/Berlin"),
        ("드레스덴 고전거장 회화관", "독일", "드레스덴", 51.0534, 13.7347, "Europe/Berlin"),
        ("빈 미술사 박물관", "오스트리아", "빈", 48.2038, 16.3617, "Europe/Vienna"),
        ("벨베데레 궁전", "오스트리아", "빈", 48.1915, 16.3809, "Europe/Vienna"),
        ("레오폴트 미술관", "오스트리아", "빈", 48.2026, 16.3590, "Europe/Vienna"),
        ("우피치 미술관", "이탈리아", "피렌체", 43.7678, 11.2553, "Europe/Rome"),
        ("아카데미아 미술관", "이탈리아", "피렌체", 43.7768, 11.2587, "Europe/Rome"),
        ("보르게세 미술관", "이탈리아", "로마", 41.9142, 12.4921, "Europe/Rome"),
        ("바티칸 박물관", "바티칸", "바티칸", 41.9065, 12.4536, "Europe/Vatican"),
        ("브레라 미술관", "이탈리아", "밀라노", 45.4720, 9.1880, "Europe/Rome"),
        ("페기 구겐하임 미술관", "이탈리아", "베네치아", 45.4308, 12.3315, "Europe/Rome"),
        ("프라도 미술관", "스페인", "마드리드", 40.4138, -3.6921, "Europe/Madrid"),
        ("레이나 소피아 미술관", "스페인", "마드리드", 40.4080, -3.6946, "Europe/Madrid"),
        ("티센보르네미사 미술관", "스페인", "마드리드", 40.4160, -3.6949, "Europe/Madrid"),
        ("피카소 미술관", "스페인", "바르셀로나", 41.3853, 2.1808, "Europe/Madrid"),
        ("구겐하임 빌바오", "스페인", "빌바오", 43.2687, -2.9340, "Europe/Madrid"),
        ("뭉크 미술관", "노르웨이", "오슬로", 59.9058, 10.7551, "Europe/Oslo"),
        ("노르웨이 국립미술관", "노르웨이", "오슬로", 59.9115, 10.7292, "Europe/Oslo"),
        ("루이지애나 현대미술관", "덴마크", "훔레베크", 55.9697, 12.5432, "Europe/Copenhagen"),
        ("메트로폴리탄 미술관", "미국", "뉴욕", 40.7794, -73.9632, "America/New_York"),
        ("뉴욕 현대미술관(MoMA)", "미국", "뉴욕", 40.7614, -73.9776, "America/New_York"),
        ("구겐하임 미술관", "미국", "뉴욕", 40.7830, -73.9590, "America/New_York"),
        ("휘트니 미술관", "미국", "뉴욕", 40.7396, -74.0089, "America/New_York"),
        ("프릭 컬렉션", "미국", "뉴욕", 40.7712, -73.9673, "America/New_York"),
        ("워싱턴 국립미술관", "미국", "워싱턴 D.C.", 38.8913, -77.0199, "America/New_York"),
        ("보스턴 미술관", "미국", "보스턴", 42.3394, -71.0940, "America/New_York"),
        ("필라델피아 미술관", "미국", "필라델피아", 39.9656, -75.1810, "America/New_York"),
        ("시카고 미술관", "미국", "시카고", 41.8796, -87.6237, "America/Chicago"),
        ("게티 센터", "미국", "로스앤젤레스", 34.0780, -118.4741, "America/Los_Angeles"),
        ("로스앤젤레스 카운티 미술관(LACMA)", "미국", "로스앤젤레스", 34.0639, -118.3592, "America/Los_Angeles"),
        ("샌프란시스코 현대미술관", "미국", "샌프란시스코", 37.7857, -122.4011, "America/Los_Angeles"),
    ]
}
